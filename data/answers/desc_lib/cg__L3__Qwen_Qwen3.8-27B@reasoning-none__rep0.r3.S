    .text
    .globl cg
    .type cg, @function

# double cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)
#
# System V AMD64 calling convention:
#   %rdi = nx
#   %rsi = ny
#   %rdx = nz
#   %rcx = iters
#   %r8  = b
#   %r9  = x
#   8(%rsp) = work
#
# Returns r.r of the final residual in %xmm0.

    .p2align 4

cg:
    # Prologue
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    movq    %rsp, %rbp

    # Save arguments
    movq    %rdi, %r12          # nx
    movq    %rsi, %r13          # ny
    movq    %rdx, %r14          # nz
    movq    %rcx, %r15          # iters
    movq    %r8,  %r10          # b
    movq    %r9,  %r11          # x
    movq    8(%rbp), %rbx       # work

    # Compute n = nx * ny * nz
    movq    %r12, %rax
    imulq   %r13, %rax          # nx * ny
    imulq   %r14, %rax          # n = nx*ny*nz
    movq    %rax, -8(%rbp)      # store n

    # Compute ny_nz = ny * nz
    movq    %r13, %rax
    imulq   %r14, %rax
    movq    %rax, -16(%rbp)     # store ny_nz

    # Layout in work:
    #   work[0 .. n-1]     : aresult (A * v)
    #   work[n .. 2n-1]    : r (residual)
    #   work[2n .. 3n-1]   : p (search direction)

    # Compute pointers
    movq    -8(%rbp), %rax
    imulq   $8, %rax            # r offset = n*8
    leaq    (%rbx, %rax), %rax  # r_ptr = work + n*8
    movq    %rax, -24(%rbp)

    movq    -8(%rbp), %rax
    imulq   $16, %rax           # p offset = 2n*8
    leaq    (%rbx, %rax), %rax  # p_ptr = work + 2n*8
    movq    %rax, -32(%rbp)

    # Helper macro-like pattern for A*u computation
    # We'll write the A*u loop for a given source pointer and dest pointer.
    # Source: r11 for initial x, rax (loaded from -32(%rbp)) for p in CG iterations.
    # Dest: rbx (work base)

    # --- Step 1: Compute A*x into aresult (work[0..n-1]) ---
    # Source: %r11 (x), Dest: %rbx (work)
    movq    $0, %rcx                    # i = 0
.L_ax_i_loop:
    cmpq    %r12, %rcx
    jge     .L_ax_done
    movq    $0, %rdx                    # j = 0
.L_ax_j_loop:
    cmpq    %r13, %rdx
    jge     .L_ax_next_i
    # base_idx = (i*ny + j) * nz
    movq    %rcx, %rax
    imulq   %r13, %rax
    addq    %rdx, %rax
    imulq   %r14, %rax
    movq    $0, %rsi                    # k = 0
.L_ax_k_loop:
    cmpq    %r14, %rsi
    jge     .L_ax_next_j
    # idx = base_idx + k
    leaq    (%rax, %rsi), %rdi         # idx

    # Load u[i,j,k] from source (%r11)
    leaq    (%r11, %rdi, 8), %rax
    movsd   (%rax), %xmm0
    # 6 * u[i,j,k]
    movsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm0
    addsd   %xmm1, %xmm0
    addsd   %xmm1, %xmm0
    addsd   %xmm1, %xmm0
    addsd   %xmm1, %xmm0
    addsd   %xmm1, %xmm0

    # Subtract neighbours (if in bounds)
    # i-1
    testq   %rcx, %rcx
    jz      .L_ax_no_im1
    movq    -16(%rbp), %rax
    subq    %rax, %rdi
    leaq    (%r11, %rdi, 8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_ax_no_im1:
    # i+1
    movq    %r12, %rax
    decq    %rax
    cmpq    %rcx, %rax
    jge     .L_ax_no_ip1
    movq    -16(%rbp), %rax
    addq    %rax, %rdi
    leaq    (%r11, %rdi, 8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_ax_no_ip1:
    # j-1
    testq   %rdx, %rdx
    jz      .L_ax_no_jm1
    movq    %r14, %rax
    subq    %rax, %rdi
    leaq    (%r11, %rdi, 8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_ax_no_jm1:
    # j+1
    movq    %r13, %rax
    decq    %rax
    cmpq    %rdx, %rax
    jge     .L_ax_no_jp1
    movq    %r14, %rax
    addq    %rax, %rdi
    leaq    (%r11, %rdi, 8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_ax_no_jp1:
    # k-1
    testq   %rsi, %rsi
    jz      .L_ax_no_km1
    decq    %rdi
    leaq    (%r11, %rdi, 8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_ax_no_km1:
    # k+1
    movq    %r14, %rax
    decq    %rax
    cmpq    %rsi, %rax
    jge     .L_ax_no_kp1
    incq    %rdi
    leaq    (%r11, %rdi, 8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_ax_no_kp1:
    # Store to aresult at work[idx]
    leaq    (%rbx, %rdi, 8), %rax
    movsd   %xmm0, (%rax)
    incq    %rsi
    jmp     .L_ax_k_loop
.L_ax_next_j:
    incq    %rdx
    jmp     .L_ax_j_loop
.L_ax_next_i:
    incq    %rcx
    jmp     .L_ax_i_loop
.L_ax_done:

    # --- Step 2: r = b - A*x, stored in work[n..2n-1] ---
    movq    -24(%rbp), %rax             # r_ptr
    movq    -8(%rbp), %rcx              # n
    xorq    %rdx, %rdx                  # idx = 0
    movq    %r10, %rsi                  # b
    movq    %rbx, %rdi                  # aresult (work)
.L_r_init_loop:
    testq   %rcx, %rcx
    jz      .L_r_init_done
    leaq    (%rsi, %rdx, 8), %r8
    leaq    (%rdi, %rdx, 8), %r9
    leaq    (%rax, %rdx, 8), %r11
    movsd   (%r8), %xmm0
    movsd   (%r9), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%r11)
    incq    %rdx
    decq    %rcx
    jmp     .L_r_init_loop
.L_r_init_done:

    # --- Step 3: p = r (copy r to p) ---
    movq    -24(%rbp), %rax             # r_ptr
    movq    -32(%rbp), %rdi             # p_ptr
    movq    -8(%rbp), %rcx              # n
    xorq    %rdx, %rdx
.L_p_copy_loop:
    testq   %rcx, %rcx
    jz      .L_p_copy_done
    leaq    (%rax, %rdx, 8), %rsi
    leaq    (%rdi, %rdx, 8), %r9
    movsd   (%rsi), %xmm0
    movsd   %xmm0, (%r9)
    incq    %rdx
    decq    %rcx
    jmp     .L_p_copy_loop
.L_p_copy_done:

    # --- Step 4: Compute rr = r.r ---
    movq    -24(%rbp), %rax             # r_ptr
    movq    -8(%rbp), %rcx              # n
    xorq    %rdx, %rdx
    xorps   %xmm0, %xmm0                # accumulator = 0
.L_rr_loop:
    testq   %rcx, %rcx
    jz      .L_rr_done
    leaq    (%rax, %rdx, 8), %rsi
    movsd   (%rsi), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    incq    %rdx
    decq    %rcx
    jmp     .L_rr_loop
.L_rr_done:
    # xmm0 = rr
    movsd   %xmm0, -40(%rbp)            # save rr on stack

    # --- Main CG loop ---
    movq    %r15, %rcx                  # iters
    testq   %rcx, %rcx
    jz      .L_cg_done

.L_cg_iter:
    # Compute A*p into aresult (work[0..n-1])
    # Source: p at -32(%rbp), Dest: %rbx (work)
    movq    -32(%rbp), %r11             # load p_ptr into r11 as source

    movq    $0, %rcx                    # i = 0
.L_ap_i_loop:
    cmpq    %r12, %rcx
    jge     .L_ap_done
    movq    $0, %rdx                    # j = 0
.L_ap_j_loop:
    cmpq    %r13, %rdx
    jge     .L_ap_next_i
    # base_idx = (i*ny + j) * nz
    movq    %rcx, %rax
    imulq   %r13, %rax
    addq    %rdx, %rax
    imulq   %r14, %rax
    movq    $0, %rsi                    # k = 0
.L_ap_k_loop:
    cmpq    %r14, %rsi
    jge     .L_ap_next_j
    # idx = base_idx + k
    leaq    (%rax, %rsi), %rdi         # idx

    # Load p[i,j,k] from source (%r11)
    leaq    (%r11, %rdi, 8), %rax
    movsd   (%rax), %xmm0
    # 6 * p[i,j,k]
    movsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm0
    addsd   %xmm1, %xmm0
    addsd   %xmm1, %xmm0
    addsd   %xmm1, %xmm0
    addsd   %xmm1, %xmm0
    addsd   %xmm1, %xmm0

    # Subtract neighbours
    # i-1
    testq   %rcx, %rcx
    jz      .L_ap_no_im1
    movq    -16(%rbp), %rax
    subq    %rax, %rdi
    leaq    (%r11, %rdi, 8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_ap_no_im1:
    # i+1
    movq    %r12, %rax
    decq    %rax
    cmpq    %rcx, %rax
    jge     .L_ap_no_ip1
    movq    -16(%rbp), %rax
    addq    %rax, %rdi
    leaq    (%r11, %rdi, 8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_ap_no_ip1:
    # j-1
    testq   %rdx, %rdx
    jz      .L_ap_no_jm1
    movq    %r14, %rax
    subq    %rax, %rdi
    leaq    (%r11, %rdi, 8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_ap_no_jm1:
    # j+1
    movq    %r13, %rax
    decq    %rax
    cmpq    %rdx, %rax
    jge     .L_ap_no_jp1
    movq    %r14, %rax
    addq    %rax, %rdi
    leaq    (%r11, %rdi, 8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_ap_no_jp1:
    # k-1
    testq   %rsi, %rsi
    jz      .L_ap_no_km1
    decq    %rdi
    leaq    (%r11, %rdi, 8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_ap_no_km1:
    # k+1
    movq    %r14, %rax
    decq    %rax
    cmpq    %rsi, %rax
    jge     .L_ap_no_kp1
    incq    %rdi
    leaq    (%r11, %rdi, 8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.L_ap_no_kp1:
    # Store to aresult at work[idx]
    leaq    (%rbx, %rdi, 8), %rax
    movsd   %xmm0, (%rax)
    incq    %rsi
    jmp     .L_ap_k_loop
.L_ap_next_j:
    incq    %rdx
    jmp     .L_ap_j_loop
.L_ap_next_i:
    incq    %rcx
    jmp     .L_ap_i_loop
.L_ap_done:

    # Compute pp = p.(A p)
    movq    -32(%rbp), %rax             # p_ptr
    movq    -8(%rbp), %rcx              # n
    xorq    %rdx, %rdx
    xorps   %xmm0, %xmm0                # accumulator
.L_pp_loop:
    testq   %rcx, %rcx
    jz      .L_pp_done
    leaq    (%rax, %rdx, 8), %rsi       # p[idx]
    leaq    (%rbx, %rdx, 8), %r9        # aresult[idx]
    movsd   (%rsi), %xmm1
    movsd   (%r9), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    incq    %rdx
    decq    %rcx
    jmp     .L_pp_loop
.L_pp_done:
    # xmm0 = pp

    # Load rr from stack
    movsd   -40(%rbp), %xmm1            # xmm1 = rr

    # alpha = rr / pp
    divsd   %xmm0, %xmm1                # xmm1 = alpha

    # Update x: x += alpha * p
    movq    -8(%rbp), %rcx              # n
    xorq    %rdx, %rdx
    movq    -32(%rbp), %rax             # p_ptr
.L_x_update_loop:
    testq   %rcx, %rcx
    jz      .L_x_update_done
    leaq    (%r11, %rdx, 8), %rsi       # x[idx]
    leaq    (%rax, %rdx, 8), %r9        # p[idx]
    movsd   (%r9), %xmm2
    mulsd   %xmm1, %xmm2                # alpha * p[idx]
    addsd   %xmm2, (%rsi)               # x[idx] += alpha * p[idx]
    incq    %rdx
    decq    %rcx
    jmp     .L_x_update_loop
.L_x_update_done:

    # Update r: r -= alpha * (A p)
    # A p is in aresult (work[0..n-1])
    movq    -8(%rbp), %rcx              # n
    xorq    %rdx, %rdx
    movq    -24(%rbp), %rax             # r_ptr
.L_r_update_loop:
    testq   %rcx, %rcx
    jz      .L_r_update_done
    leaq    (%rax, %rdx, 8), %rsi       # r[idx]
    leaq    (%rbx, %rdx, 8), %r9        # aresult[idx]
    movsd   (%r9), %xmm2
    mulsd   %xmm1, %xmm2                # alpha * (Ap)[idx]
    movsd   (%rsi), %xmm3
    subsd   %xmm2, %xmm3                # r[idx] -= alpha * (Ap)[idx]
    movsd   %xmm3, (%rsi)
    incq    %rdx
    decq    %rcx
    jmp     .L_r_update_loop
.L_r_update_done:

    # Compute new rr = r.r
    movq    -24(%rbp), %rax             # r_ptr
    movq    -8(%rbp), %rcx              # n
    xorq    %rdx, %rdx
    xorps   %xmm0, %xmm0                # accumulator
.L_new_rr_loop:
    testq   %rcx, %rcx
    jz      .L_new_rr_done
    leaq    (%rax, %rdx, 8), %rsi
    movsd   (%rsi), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    incq    %rdx
    decq    %rcx
    jmp     .L_new_rr_loop
.L_new_rr_done:
    # xmm0 = new_rr

    # beta = new_rr / old_rr
    movsd   -40(%rbp), %xmm1            # xmm1 = old_rr
    divsd   %xmm1, %xmm0                # xmm0 = beta

    # Update p: p = r + beta * p
    movq    -8(%rbp), %rcx              # n
    xorq    %rdx, %rdx
    movq    -24(%rbp), %rax             # r_ptr
    movq    -32(%rbp), %rdi             # p_ptr
.L_p_update_loop:
    testq   %rcx, %rcx
    jz      .L_p_update_done
    leaq    (%rax, %rdx, 8), %rsi       # r[idx]
    leaq    (%rdi, %rdx, 8), %r9        # p[idx]
    movsd   (%r9), %xmm2
    mulsd   %xmm0, %xmm2                # beta * p[idx]
    movsd   (%rsi), %xmm3
    addsd   %xmm2, %xmm3                # r[idx] + beta * p[idx]
    movsd   %xmm3, (%r9)                # store to p[idx]
    incq    %rdx
    decq    %rcx
    jmp     .L_p_update_loop
.L_p_update_done:

    # Update rr for next iteration
    movsd   %xmm0, -40(%rbp)            # save new_rr as rr for next iteration

    # Decrement iteration counter
    movq    %r15, %rax
    decq    %rax
    cmpq    $0, %rax
    jg      .L_cg_iter
    movq    %rax, %r15                  # not strictly needed, we check with iters

    # Actually, let me use a proper loop counter
    # Let me restructure: use a separate counter

    # For simplicity, let me use %r15 as remaining iterations
    # Reload and check
    jmp     .L_cg_iter_check

.L_cg_iter_check:
    movq    %r15, %rax
    decq    %rax
    cmpq    $0, %rax
    jle     .L_cg_done
    movq    %rax, %r15
    jmp     .L_cg_iter

.L_cg_done:
    # Final rr is in -40(%rbp) if we did iterations, or we computed it initially
    # Actually, rr was updated in the last iteration's new_rr calculation
    # But if iters=0, we never entered the loop, so rr is in -40(%rbp)
    movsd   -40(%rbp), %xmm0

    # Epilogue
    movq    %rbp, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size cg, .-cg
