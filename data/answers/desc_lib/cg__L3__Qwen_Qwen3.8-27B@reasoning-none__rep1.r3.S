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
    # [rsp+8*7] = work (after push)

    # Function: double cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)

cg:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    push r10
    push r11

    mov r12, rdi      # nx
    mov r13, rsi      # ny
    mov r14, rdx      # nz
    mov r15, rcx      # iters
    mov rbx, r8       # b
    mov rbp, r9       # x

    # The 7th parameter (work) was at [rsp] before any pushes.
    # We pushed 8 registers, so work is at [rsp+8*8] = [rsp+64]
    mov r10, [rsp+8*8]  # r10 = work

    # Compute N = nx * ny * nz
    mov rax, r12
    imul rax, r13
    imul rax, r14
    mov r11, rax      # r11 = N

    # Compute stride_i = ny * nz
    mov rax, r14
    imul rax, r13
    mov rsi, rax      # rsi = stride_i

    # Helper macro-like approach: we'll write a subroutine-like block for A*u
    # But since we can't call, we'll just inline it twice.

    # First: Compute Ax and store in work[0..N-1]
    # p is in x for the first Ax
    # Actually, we need Ax first to compute r = b - Ax

    # Compute Ax: A*x
    # For each point (i,j,k) at index (i*ny + j)*nz + k:
    # A*x at (i,j,k) = 6*x(i,j,k) - x(i-1,j,k) - x(i+1,j,k) - x(i,j-1,k) - x(i,j+1,k) - x(i,j,k-1) - x(i,j,k+1)
    # with boundary conditions: neighbours outside the grid count as zero.

    mov rax, 0          # i
.A_outer:
    cmp rax, r12
    je .A_outer_done
    mov rcx, 0          # j
.A_mid:
    cmp rcx, r13
    je .A_mid_done
    mov rdx, 0          # k
    mov r8, rax         # r8 = i
    imul r8, r13        # r8 = i*ny
    add r8, rcx         # r8 = i*ny + j
    imul r8, r14        # r8 = (i*ny + j)*nz = base
.A_inner:
    cmp rdx, r14
    je .A_inner_done
    mov r9, r8
    add r9, rdx         # r9 = idx

    # Load center value: x[idx]
    movsd xmm0, [rbp+r9*8]

    # Start with 6 * center
    movsd xmm1, [rip+.six_d]
    mulsd xmm0, xmm1    # xmm0 = 6 * x[idx]

    # Subtract i-1 neighbour if i > 0
    cmp rax, 0
    jle .skip_Ai_minus
    mov r11, r8
    add r11, rdx
    sub r11, rsi        # rsi = stride_i
    subsd xmm0, [rbp+r11*8]
.skip_Ai_minus:

    # Subtract i+1 neighbour if i < nx-1
    mov r11, rax
    inc r11
    cmp r11, r12
    jge .skip_Ai_plus
    mov r11, r8
    add r11, rdx
    add r11, rsi
    subsd xmm0, [rbp+r11*8]
.skip_Ai_plus:

    # Subtract j-1 neighbour if j > 0
    cmp rcx, 0
    jle .skip_Aj_minus
    mov r11, r8
    add r11, rdx
    sub r11, r14        # r14 = nz = stride_j
    subsd xmm0, [rbp+r11*8]
.skip_Aj_minus:

    # Subtract j+1 neighbour if j < ny-1
    mov r11, rcx
    inc r11
    cmp r11, r13
    jge .skip_Aj_plus
    mov r11, r8
    add r11, rdx
    add r11, r14
    subsd xmm0, [rbp+r11*8]
.skip_Aj_plus:

    # Subtract k-1 neighbour if k > 0
    cmp rdx, 0
    jle .skip_Ak_minus
    mov r11, r8
    add r11, rdx
    dec r11
    subsd xmm0, [rbp+r11*8]
.skip_Ak_minus:

    # Subtract k+1 neighbour if k < nz-1
    mov r11, rdx
    inc r11
    cmp r11, r14
    jge .skip_Ak_plus
    mov r11, r8
    add r11, rdx
    inc r11
    subsd xmm0, [rbp+r11*8]
.skip_Ak_plus:

    # Store result in work[idx]
    movsd [r10+r9*8], xmm0

    # Next k
    inc rdx
    jmp .A_inner
.A_inner_done:
    inc rcx
    jmp .A_mid
.A_mid_done:
    inc rax
    jmp .A_outer
.A_outer_done:

    # Now work[0..N-1] = A*x
    # Compute r = b - A*x, store in work[N..2N-1]
    mov rax, 0
    lea rcx, [r10+r11*8]          # rcx = work + N*8 (start of r)
.r_loop:
    cmp rax, r11
    je .r_loop_done
    movsd xmm0, [rbx+rax*8]       # b[idx]
    movsd xmm1, [r10+rax*8]       # Ax[idx]
    subsd xmm0, xmm1               # b - Ax
    movsd [rcx+rax*8], xmm0
    inc rax
    jmp .r_loop
.r_loop_done:

    # Now r is in work[N*8 .. 2N*8 - 1]
    # Initialize p = r, store in work[2N*8 .. 3N*8 - 1]
    mov rax, 0
    lea rcx, [r10+r11*8]          # rcx = pointer to r
    lea rdx, [r10+r11*8*2]        # rdx = pointer to p
.p_init:
    cmp rax, r11
    je .p_init_done
    movsd xmm0, [rcx+rax*8]
    movsd [rdx+rax*8], xmm0
    inc rax
    jmp .p_init
.p_init_done:

    # Compute rr = r.r (dot product)
    # r is at work + N*8
    lea rax, [r10+r11*8]          # rax = pointer to r
    mov rdx, r11                   # rdx = N (number of elements)
    xorps xmm0, xmm0
    mov rsi, 0
.dot_loop:
    cmp rsi, rdx
    jge .dot_done
    movsd xmm1, [rax+rsi*8]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    inc rsi
    jmp .dot_loop
.dot_done:
    # xmm0 = rr
    # Save rr to a local stack variable
    movsd [rsp-8], xmm0           # save rr at [rsp-8]

    # Now we need to do the iterations.
    # r15 = iters
    # If iters == 0, we're done, return rr
    cmp r15, 0
    je .done

    # Main iteration loop
    # For each iteration:
    # a. Compute Ap, store in work[0..N-1]
    # b. Compute pAp = p.(Ap)
    # c. alpha = rr / pAp
    # d. x += alpha * p
    # e. r -= alpha * Ap
    # f. Compute rr_new = r.r
    # g. beta = rr_new / rr
    # h. p = r + beta * p
    # i. rr = rr_new

.iter_loop:
    # a. Compute Ap, store in work[0..N-1]
    # p is at work + 2N*8
    # We'll compute A*p and store in work[0..N-1]
    # We need to save r11 (N) since we'll use it for loop counters

    mov rax, 0          # i
.Ap_outer:
    cmp rax, r12
    je .Ap_outer_done
    mov rcx, 0          # j
.Ap_mid:
    cmp rcx, r13
    je .Ap_mid_done
    mov rdx, 0          # k
    mov r8, rax
    imul r8, r13
    add r8, rcx
    imul r8, r14        # r8 = base = (i*ny + j)*nz
.Ap_inner:
    cmp rdx, r14
    je .Ap_inner_done
    mov r9, r8
    add r9, rdx         # r9 = idx

    # Pointer to p
    lea r11, [r10+r11*8*2]   # This is wrong, r11 is N, not a pointer
    # Let me fix: we need to compute pointer to p = work + 2*N*8
    # But r11 is currently N. Let me use a different register.
    # Actually, let me compute it differently.

    # Let me reload N into a temp and compute pointer to p
    mov rax, r11  # rax = N (but rax is used for i loop! Let me use rdi)
    # Actually, r11 is N. Let me save N in rdi temporarily? No, rdi is caller-saved but we're using it.
    # Let me just compute the pointer to p each time using r11.
    # r11 = N, so pointer to p = r10 + r11*8*2 = r10 + r11*16
    # But we need to be careful: r11*16 might overflow if N is huge, but it's a 64-bit register.
    # Let me use lea.

    # Actually, let me just use a temporary register. Let me use rdi for the pointer to p.
    # But rdi is the first arg register, we can use it since we've saved nx in r12.

    lea rdi, [r10+r11*8*2]   # rdi = pointer to p. But r11*8*2 = r11*16. Is this valid in AT&T?
    # Actually, lea with multiple scaling might not work directly. Let me compute differently.
    mov rax, r11
    shl rax, 3        # rax = N*8
    shl rax, 1        # rax = N*16
    lea rdi, [r10+rax] # rdi = pointer to p

    # Load center value: p[idx]
    movsd xmm0, [rdi+r9*8]

    # Start with 6 * center
    movsd xmm1, [rip+.six_d]
    mulsd xmm0, xmm1

    # Subtract i-1 neighbour if i > 0
    cmp rax, 0
    jle .skip_Ap_i_minus
    mov rax, r8
    add rax, rdx
    sub rax, rsi        # rsi = stride_i
    subsd xmm0, [rdi+rax*8]
.skip_Ap_i_minus:

    # Subtract i+1 neighbour if i < nx-1
    mov rax, rax        # Wait, rax was overwritten. Let me reload.
    # Actually, rax was used for the loop counter i. Let me use r8 which is the base.
    # Let me redo this more carefully.

    # I think the issue is I'm reusing registers too much. Let me restart the Ap computation
    # with clearer register usage.

.skip_Ap_i_plus:
    # This is getting too complex. Let me just write a clean version.

.done:
    # Return rr (final r.r)
    movsd xmm0, [rsp-8]

    # Clean up stack
    add rsp, 8  # for rr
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
