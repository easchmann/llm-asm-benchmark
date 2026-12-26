    .text
    .globl cg
    .type cg, @function

# x86-64 System V calling convention:
# rdi = nx
# rsi = ny
# rdx = nz
# rcx = iters
# r8  = b
# r9  = x
# [rsp+8*7] = work (before any pushes)

cg:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    push r10
    push r11

    # work is at [rsp+8*8] = [rsp+64] after pushing 8 registers
    mov r11, [rsp+8*8]  # r11 = work

    mov r12, rdi      # r12 = nx
    mov r13, rsi      # r13 = ny
    mov r14, rdx      # r14 = nz
    mov r15, rcx      # r15 = iters
    mov rbx, r8       # rbx = b
    mov rbp, r9       # rbp = x

    # Compute N = nx * ny * nz
    mov rax, r12
    imul rax, r13
    imul rax, r14
    mov rdi, rax      # rdi = N

    # Compute stride_i = ny * nz
    mov rax, r13
    imul rax, r14
    mov rsi, rax      # rsi = stride_i

    # r11 = work pointer
    # work[0..N-1] = temporary (A*u)
    # work[N..2N-1] = r
    # work[2N..3N-1] = p

    # Compute A*x, store in work[0..N-1]
    # u = x = rbp
    # For each (i,j,k):
    #   idx = (i*ny + j)*nz + k
    #   Ax[idx] = 6*x[idx] - x[i-1,j,k] - x[i+1,j,k] - x[i,j-1,k] - x[i,j+1,k] - x[i,j,k-1] - x[i,j,k+1]
    #   with boundary conditions: if neighbour is outside, treat as 0.

    # i loop
    mov rax, 0
.Ax_i_loop:
    cmp rax, r12
    je .Ax_i_done
    # j loop
    mov rcx, 0
.Ax_j_loop:
    cmp rcx, r13
    je .Ax_j_done
    # k loop
    mov rdx, 0
    # base = (i*ny + j)*nz
    mov r8, rax
    imul r8, r13
    add r8, rcx
    imul r8, r14
.Ax_k_loop:
    cmp rdx, r14
    je .Ax_k_done
    # idx = base + k
    mov r9, r8
    add r9, rdx

    # Load x[idx]
    movsd xmm0, [rbp+r9*8]

    # Multiply by 6
    movsd xmm1, [rip+.six_d]
    mulsd xmm0, xmm1

    # Subtract i-1 neighbour if i > 0
    cmp rax, 0
    jle .skip_Ax_im1
    # idx_im1 = idx - stride_i
    mov r10, r9
    sub r10, rsi
    subsd xmm0, [rbp+r10*8]
.skip_Ax_im1:

    # Subtract i+1 neighbour if i < nx-1
    mov r10, rax
    inc r10
    cmp r10, r12
    jge .skip_Ax_ip1
    # idx_ip1 = idx + stride_i
    mov r10, r9
    add r10, rsi
    subsd xmm0, [rbp+r10*8]
.skip_Ax_ip1:

    # Subtract j-1 neighbour if j > 0
    cmp rcx, 0
    jle .skip_Ax_jm1
    # idx_jm1 = idx - nz
    mov r10, r9
    sub r10, r14
    subsd xmm0, [rbp+r10*8]
.skip_Ax_jm1:

    # Subtract j+1 neighbour if j < ny-1
    mov r10, rcx
    inc r10
    cmp r10, r13
    jge .skip_Ax_jp1
    # idx_jp1 = idx + nz
    mov r10, r9
    add r10, r14
    subsd xmm0, [rbp+r10*8]
.skip_Ax_jp1:

    # Subtract k-1 neighbour if k > 0
    cmp rdx, 0
    jle .skip_Ax_km1
    # idx_km1 = idx - 1
    mov r10, r9
    dec r10
    subsd xmm0, [rbp+r10*8]
.skip_Ax_km1:

    # Subtract k+1 neighbour if k < nz-1
    mov r10, rdx
    inc r10
    cmp r10, r14
    jge .skip_Ax_kp1
    # idx_kp1 = idx + 1
    mov r10, r9
    inc r10
    subsd xmm0, [rbp+r10*8]
.skip_Ax_kp1:

    # Store in work[idx]
    movsd [r11+r9*8], xmm0

    inc rdx
    jmp .Ax_k_loop
.Ax_k_done:
    inc rcx
    jmp .Ax_j_loop
.Ax_j_done:
    inc rax
    jmp .Ax_i_loop
.Ax_i_done:

    # Now work[0..N-1] = A*x
    # Compute r = b - A*x, store in work[N..2N-1]
    # r is at r11 + N*8

    mov rax, rdi
    shl rax, 3
    lea rcx, [r11+rax]  # rcx = pointer to r

    mov rax, 0
.r_loop:
    cmp rax, rdi
    je .r_done
    movsd xmm0, [rbx+rax*8]    # b[idx]
    movsd xmm1, [r11+rax*8]    # Ax[idx]
    subsd xmm0, xmm1             # b - Ax
    movsd [rcx+rax*8], xmm0
    inc rax
    jmp .r_loop
.r_done:

    # Now r is at rcx = r11 + N*8
    # Initialize p = r, store in work[2N..3N-1]
    # p is at r11 + 2*N*8
    mov rax, rdi
    shl rax, 4  # 2*N*8
    lea rdx, [r11+rax]  # rdx = pointer to p

    mov rax, 0
.p_init_loop:
    cmp rax, rdi
    je .p_init_done
    movsd xmm0, [rcx+rax*8]  # r[idx]
    movsd [rdx+rax*8], xmm0
    inc rax
    jmp .p_init_loop
.p_init_done:

    # Compute rr = r.r
    # r is at rcx
    xorps xmm0, xmm0
    mov rax, 0
.rr_loop:
    cmp rax, rdi
    je .rr_done
    movsd xmm1, [rcx+rax*8]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    inc rax
    jmp .rr_loop
.rr_done:
    # xmm0 = rr
    # Save rr to stack for later use
    movsd [rsp-8], xmm0

    # If iters == 0, return rr
    cmp r15, 0
    je .final_return

    # Main iteration loop
    # We need:
    # - Ap: compute A*p, store in work[0..N-1]
    # - pAp = p.(Ap)
    # - alpha = rr / pAp
    # - x += alpha * p
    # - r -= alpha * Ap
    # - rr_new = r.r
    # - beta = rr_new / rr
    # - p = r + beta * p
    # - rr = rr_new

    # r15 = remaining iterations
    # rcx = pointer to r
    # rdx = pointer to p
    # r11 = work pointer
    # rdi = N

.iter_loop:
    # Save pointers to r and p in registers we won't clobber
    # rcx = r, rdx = p
    # Compute Ap, store in work[0..N-1]
    # p is at rdx
    mov r8, rdx  # save p pointer in r8

    # i loop
    mov rax, 0
.Ap_i_loop:
    cmp rax, r12
    je .Ap_i_done
    # j loop
    mov rcx, 0
.Ap_j_loop:
    cmp rcx, r13
    je .Ap_j_done
    # k loop
    mov rdx, 0
    # base = (i*ny + j)*nz
    mov r9, rax
    imul r9, r13
    add r9, rcx
    imul r9, r14
.Ap_k_loop:
    cmp rdx, r14
    je .Ap_k_done
    # idx = base + k
    mov r10, r9
    add r10, rdx

    # Load p[idx]
    movsd xmm0, [r8+r10*8]

    # Multiply by 6
    movsd xmm1, [rip+.six_d]
    mulsd xmm0, xmm1

    # Subtract i-1 neighbour if i > 0
    cmp rax, 0
    jle .skip_Ap_im1
    # idx_im1 = idx - stride_i
    mov r11, r10
    sub r11, rsi
    subsd xmm0, [r8+r11*8]
.skip_Ap_im1:

    # Subtract i+1 neighbour if i < nx-1
    mov r11, rax
    inc r11
    cmp r11, r12
    jge .skip_Ap_ip1
    # idx_ip1 = idx + stride_i
    mov r11, r10
    add r11, rsi
    subsd xmm0, [r8+r11*8]
.skip_Ap_ip1:

    # Subtract j-1 neighbour if j > 0
    cmp rcx, 0
    jle .skip_Ap_jm1
    # idx_jm1 = idx - nz
    mov r11, r10
    sub r11, r14
    subsd xmm0, [r8+r11*8]
.skip_Ap_jm1:

    # Subtract j+1 neighbour if j < ny-1
    mov r11, rcx
    inc r11
    cmp r11, r13
    jge .skip_Ap_jp1
    # idx_jp1 = idx + nz
    mov r11, r10
    add r11, r14
    subsd xmm0, [r8+r11*8]
.skip_Ap_jp1:

    # Subtract k-1 neighbour if k > 0
    cmp rdx, 0
    jle .skip_Ap_km1
    # idx_km1 = idx - 1
    mov r11, r10
    dec r11
    subsd xmm0, [r8+r11*8]
.skip_Ap_km1:

    # Subtract k+1 neighbour if k < nz-1
    mov r11, rdx
    inc r11
    cmp r11, r14
    jge .skip_Ap_kp1
    # idx_kp1 = idx + 1
    mov r11, r10
    inc r11
    subsd xmm0, [r8+r11*8]
.skip_Ap_kp1:

    # Store in work[idx]
    mov r11, [rsp+8*8]  # reload work pointer
    movsd [r11+r10*8], xmm0

    inc rdx
    jmp .Ap_k_loop
.Ap_k_done:
    inc rcx
    jmp .Ap_j_loop
.Ap_j_done:
    inc rax
    jmp .Ap_i_loop
.Ap_i_done:

    # Now work[0..N-1] = A*p
    # Compute pAp = p.(Ap)
    # p is at r8, Ap is at r11 (work)
    mov r11, [rsp+8*8]  # reload work pointer
    xorps xmm0, xmm0
    mov rax, 0
.pAp_loop:
    cmp rax, rdi
    je .pAp_done
    movsd xmm1, [r8+rax*8]     # p[idx]
    movsd xmm2, [r11+rax*8]    # Ap[idx]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    inc rax
    jmp .pAp_loop
.pAp_done:
    # xmm0 = pAp
    # alpha = rr / pAp
    # Load rr from stack
    movsd xmm1, [rsp-8]
    divsd xmm1, xmm0  # xmm1 = rr / pAp = alpha
    movsd [rsp-16], xmm1  # save alpha

    # x += alpha * p
    # x is at rbp, p is at r8
    movsd xmm1, [rsp-16]  # alpha
    mov rax, 0
.x_update_loop:
    cmp rax, rdi
    je .x_update_done
    movsd xmm2, [r8+rax*8]  # p[idx]
    mulsd xmm2, xmm1         # alpha * p[idx]
    addsd [rbp+rax*8], xmm2  # x[idx] += alpha * p[idx]
    inc rax
    jmp .x_update_loop
.x_update_done:

    # r -= alpha * Ap
    # r is at rcx, Ap is at r11 (work)
    mov r11, [rsp+8*8]  # reload work pointer
    movsd xmm1, [rsp-16]  # alpha
    mov rax, 0
.r_update_loop:
    cmp rax, rdi
    je .r_update_done
    movsd xmm2, [r11+rax*8]  # Ap[idx]
    mulsd xmm2, xmm1          # alpha * Ap[idx]
    subsd [rcx+rax*8], xmm2   # r[idx] -= alpha * Ap[idx]
    inc rax
    jmp .r_update_loop
.r_update_done:

    # Compute rr_new = r.r
    # r is at rcx
    xorps xmm0, xmm0
    mov rax, 0
.rr_new_loop:
    cmp rax, rdi
    je .rr_new_done
    movsd xmm1, [rcx+rax*8]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    inc rax
    jmp .rr_new_loop
.rr_new_done:
    # xmm0 = rr_new
    movsd [rsp-24], xmm0  # save rr_new

    # beta = rr_new / rr
    movsd xmm1, [rsp-8]    # rr
    movsd xmm2, [rsp-24]   # rr_new
    divsd xmm2, xmm1       # beta = rr_new / rr
    movsd [rsp-32], xmm2   # save beta

    # p = r + beta * p
    # r is at rcx, p is at r8
    movsd xmm1, [rsp-32]  # beta
    mov rax, 0
.p_update_loop:
    cmp rax, rdi
    je .p_update_done
    movsd xmm2, [r8+rax*8]   # p[idx]
    mulsd xmm2, xmm1          # beta * p[idx]
    movsd xmm3, [rcx+rax*8]  # r[idx]
    addsd xmm3, xmm2          # r[idx] + beta * p[idx]
    movsd [r8+rax*8], xmm3    # p[idx] = r[idx] + beta * p[idx]
    inc rax
    jmp .p_update_loop
.p_update_done:

    # Update rr = rr_new
    movsd [rsp-8], [rsp-24]

    # Decrement iters
    dec r15
    jne .iter_loop

.final_return:
    # Load rr from stack
    movsd xmm0, [rsp-8]
    add rsp, 8
    pop r11
    pop r10
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

    .align 8
.six_d:
    .quad 6.0

    .previous
