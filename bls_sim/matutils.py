import os
import subprocess
import scipy.io as sio


def save_variables_mat(filename, **variables):
    """
    Save Python variables into a MATLAB .mat file.

    Parameters
    ----------
    filename : str
        Output .mat filename.
    **variables : dict
        Variables to save, passed as keyword arguments.
    """
    sio.savemat(filename, variables)



def run_matlab(inp_dir, variables, out_dir, script, timeout=None):

    inputs_path = os.path.join(inp_dir, "inputs.mat")

    sio.savemat(
        inputs_path,
        variables,
        do_compression=True,
        format="5",
        oned_as="row"
    )

    m_file_path = os.path.abspath(os.path.join(inp_dir, "script.m"))
    with open(m_file_path, "w", encoding="utf-8") as f:
        f.write(script)

    result = subprocess.run(
        ["matlab", "-batch", f"run('{m_file_path}')"],
        capture_output=True,
        text=True,
        timeout=timeout,
        check=False
    )

    if result.returncode != 0:
        raise RuntimeError(
            f"MATLAB execution failed.\n"
            f"STDOUT:\n{result.stdout}\n"
            f"STDERR:\n{result.stderr}"
        )
    
    outputs_path = os.path.join(out_dir, "outputs.mat")
    result = sio.loadmat(file_name=outputs_path, simplify_cells=True)

    os.remove(inputs_path)
    os.remove(m_file_path)
    os.remove(outputs_path)

    return result
