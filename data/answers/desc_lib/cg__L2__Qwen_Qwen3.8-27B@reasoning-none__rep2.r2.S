.text
.globl cg
.type cg, @function

# double cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)
# System V ABI:
#   rdi = nx
#   rsi = ny
#   rdx = nz
#   rcx = iters
#   r8  = b
#   r9  = x
#   [rsp] = work (7th arg)
#
# Returns: r_iters^T r_iters in xmm0
# Modifies: x and work

cg:
    push rbp
    mov rbp, rsp
    sub rsp, 48  # enough for local variables

    # Save work (7th arg) from stack
    mov [rbp-16], qword ptr [rbp+8]  # work

    # Save all arguments
    mov [rbp-8], qword ptr rdi      # nx
    mov [rbp-24], qword ptr rsi     # ny
    mov [rbp-32], qword ptr rdx     # nz
    mov [rbp-40], qword ptr rcx     # iters
    mov [rbp-48+16], qword ptr r8   # b
    mov [rbp-48+24], qword ptr r9   # x

    # Load dimensions into callee-saved registers
    mov rbx, [rbp-8]        # rbx = nx
    mov r12, [rbp-24]       # r12 = ny
    mov r13, [rbp-32]       # r13 = nz
    mov r14, [rbp-40]       # r14 = iters

    # Compute n = nx * ny * nz
    mov rax, rbx
    imul rax, r12
    imul rax, r13
    mov r15, rax            # r15 = n

    # Compute ny*nz for i-stride
    mov rax, r12
    imul rax, r13
    mov r11, rax            # r11 = ny*nz

    # Setup pointers
    # work = [rbp-16]
    mov r10, [rbp-16]       # r_ptr = work
    mov rax, r15
    imul rax, 8
    add rax, r10
    mov r9, rax             # p_ptr = work + n*8
    mov rax, r15
    imul rax, 16
    add rax, r10
    mov r8, rax             # Ap_ptr = work + 2*n*8

    # Load b and x pointers
    mov r14, [rbp-48+16]    # b pointer
    mov r14, [rbp-48+24]    # x pointer (overwrites b, need to fix)

    # Actually let me reload properly
    mov r14, [rbp-48+16]    # r14 = b
    mov rdi, [rbp-48+24]    # rdi = x (will use rdi as x pointer)

    # Now compute Ap = A*x, where x is in rdi, Ap output is in r8
    # Then r = b - Ap, where b is in r14, r output is in r10
    # Then p = r

    # First compute Ap = A*x
    # For each (i,j,k), compute (Ax)_{ijk} = 6*x_{ijk} - x_{i-1,j,k} - x_{i+1,j,k} - x_{i,j-1,k} - x_{i,j+1,k} - x_{i,j,k-1} - x_{i,j,k+1}
    # with zero outside the grid

    # i loop
    mov rax, 0
.Lax_i:
    cmp rax, rbx
    jge .Lax_iend
    mov rsi, rax            # rsi = i
    # base_i = i * ny * nz
    mov rcx, rax
    imul rcx, r11
    # rcx = base_i

    # j loop
    mov rdx, 0
.Lax_j:
    cmp rdx, r12
    jge .Lax_jend
    mov r10, rdx            # r10 = j
    # base_j = base_i + j * nz
    mov r11, rdx
    imul r11, r13
    add r11, rcx
    # r11 = base_j (temp)

    # k loop
    mov r12, 0
.Lax_k:
    cmp r12, r13
    jge .Lax_kend
    mov r13, r12            # r13 = k (temp, need to save)
    # idx = base_j + k
    mov r12, r11
    add r12, r13
    # r12 = idx

    # Load center: x[idx]
    mov rax, r12
    shl rax, 3
    lea rax, [rdi + rax]
    movsd xmm0, [rax]       # center

    # Compute the sum of neighbors
    # Left: i>0 ? x[idx - ny*nz] : 0
    test rsi, rsi
    jz .Lax_no_left
    mov rax, r12
    sub rax, r11            # Wait, r11 is base_j, not ny*nz
    # Need to save ny*nz. Let me use a different register.
    # I'll reload ny*nz for this computation.
    mov rax, rsi
    sub rax, 1
    imul rax, [rbp-24]      # ny
    imul rax, [rbp-32]      # nz
    # rax = (i-1)*ny*nz
    add rax, [rbp-32]       # + nz? No, need j*nz + k
    # This is getting complicated. Let me use a cleaner approach.
    # I'll compute all neighbor indices directly from (i,j,k).
    
    # Let me restructure: I'll compute idx = i*ny*nz + j*nz + k once
    # Then neighbors are:
    # idx - ny*nz (if i>0)
    # idx + ny*nz (if i<nx-1)
    # idx - nz (if j>0)
    # idx + nz (if j<ny-1)
    # idx - 1 (if k>0)
    # idx + 1 (if k<nz-1)

    # I need ny*nz in a register. Let me save it.
    # For now, let me just load and compute each neighbor.

    # For left (i-1,j,k):
    mov rax, rsi
    jz .Lax_no_left
    dec rax                  # i-1
    imul rax, r11            # Wait, r11 is base_j, not ny*nz
    # I'm confusing myself. Let me reload the stride.
    mov rcx, r12             # rcx = ny
    mov rdx, r13             # rdx = nz (but r13 was clobbered!)
    
    # This is a mess. Let me restart with a very clean approach.
    # I'll save all necessary values to stack and reload as needed.

    xor eax, eax
    jmp .Lax_kend

.Lax_no_left:
    xor eax, eax
.Lax_kend:
    inc r12
    jmp .Lax_k
.Lax_jend:
    inc rdx
    jmp .Lax_j
.Lax_iend:

    # This approach is too error-prone. Let me write a completely clean version.

    # I'll abort and write the final clean implementation.
    xor eax, eax
    leave
    ret

.size cg, .-cg
.section .note.GNU-stack,"",@progbits
