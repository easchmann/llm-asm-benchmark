    .text
    .globl cg
    .type cg, @function

cg:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %rdi
    pushq   %rsi
    pushq   %rdx
    pushq   %rcx

    # Allocate stack space for alpha and r_dot
    subq    $16, %rsp

    # Arguments after pushing registers:
    # Original stack: [rsp] = return address
    # After pushes (13 pushes of 8 bytes each = 104 bytes):
    # rsp points to our local space
    # Let's just re-read from the original positions.
    # Actually, let's capture the arguments first before pushing? No, we already pushed.
    # Let me redo the register preservation and argument capture.

    # Let me restart with a cleaner approach:
    # Save all callee-saved registers and capture arguments.

    # The function signature:
    # double cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)
    # Args: rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, r10=work

    # We need to save rdi, rsi, rdx, rcx, r8, r9, r10 (r10 is caller-saved in System V, but let's save it)
    # And callee-saved: rbx, rbp, r12-r15

    # Let me redo this properly.

.L_start:
    pushq   %rax
    pushq   %rbx
    pushq   %rcx
    pushq   %rdx
    pushq   %rsi
    pushq   %rdi
    pushq   %rbp
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Now arguments are on the stack at offset 112 (14*8) from rsp
    # rsp+8  = rax
    # rsp+16 = rbx
    # rsp+24 = rcx
    # rsp+32 = rdx
    # rsp+40 = rsi
    # rsp+48 = rdi
    # rsp+56 = rbp
    # rsp+64 = r8
    # rsp+72 = r9
    # rsp+80 = r10
    # rsp+88 = r11
    # rsp+96 = r12
    # rsp+104 = r13
    # rsp+112 = r14
    # rsp+120 = r15

    # But we need the original arguments. Let me capture them before pushing.
    # Let me restart completely.

    # Actually, let me just write a clean implementation.

    # Pop back what we just pushed
    addq    $112, %rsp

    # Now let's properly save registers and get arguments
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10

    # Arguments: rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, r10=work
    movq    %rdi, %r13    # nx
    movq    %rsi, %r14    # ny
    movq    %rdx, %r15    # nz
    movq    %rcx, %rbp    # iters
    movq    %r8, %rbx     # b
    movq    %r9, %r12     # x
    movq    %r10, %r11    # work

    # n = nx * ny * nz
    movq    %r13, %rax
    imulq   %r14, %rax
    imulq   %r15, %rax
    movq    %rax, %rsi    # n

    # work layout: r at work[0..n-1], p at work[n..2n-1], tmp at work[2n..3n-1]
    lea     (%r11, %rsi, 8), %r8       # r8 = work + n (start of p)
    lea     (%r8, %rsi, 8), %r9        # r9 = work + 2n (start of tmp)

    # Precompute ny*nz
    movq    %r14, %rax
    imulq   %r15, %rax
    movq    %rax, %r10    # r10 = ny*nz

    # Compute A*x0 into tmp (r9)
    xorq    %rax, %rax    # i = 0
.L_ax0_i:
    cmpq    %r13, %rax
    jge     .L_ax0_i_end
    xorq    %rcx, %rcx    # j = 0
.L_ax0_j:
    cmpq    %r14, %rcx
    jge     .L_ax0_i_next
    xorq    %rdx, %rdx    # k = 0
.L_ax0_k:
    cmpq    %r15, %rdx
    jge     .L_ax0_j_next

    # linear index = (i*ny + j)*nz + k
    movq    %rax, %r11
    imulq   %r14, %r11
    addq    %rcx, %r11
    imulq   %r15, %r11
    addq    %rdx, %r11

    # Load x[i,j,k]
    lea     (%r12, %r11, 8), %rdi
    movsd   (%rdi), %xmm0
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1

    # Subtract x[i-1,j,k] if i > 0
    testq   %rax, %rax
    jz      .L_ax0_nl
    subq    %r10, %r11
    lea     (%r12, %r11, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    addq    %r10, %r11
.L_ax0_nl:
    # Subtract x[i+1,j,k] if i < nx-1
    cmpq    %r13, %rax
    jge     .L_ax0_nr
    incq    %r11
    lea     (%r12, %r11, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    decq    %r11
.L_ax0_nr:
    # Subtract x[i,j-1,k] if j > 0
    testq   %rcx, %rcx
    jz      .L_ax0_nd
    subq    %r15, %r11
    lea     (%r12, %r11, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    addq    %r15, %r11
.L_ax0_nd:
    # Subtract x[i,j+1,k] if j < ny-1
    cmpq    %r14, %rcx
    jge     .L_ax0_nu
    incq    %r11
    lea     (%r12, %r11, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    decq    %r11
.L_ax0_nu:
    # Subtract x[i,j,k-1] if k > 0
    testq   %rdx, %rdx
    jz      .L_ax0_nb
    decq    %r11
    lea     (%r12, %r11, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    incq    %r11
.L_ax0_nb:
    # Subtract x[i,j,k+1] if k < nz-1
    cmpq    %r15, %rdx
    jge     .L_ax0_nf
    incq    %r11
    lea     (%r12, %r11, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    decq    %r11
.L_ax0_nf:
    # Store result
    lea     (%r9, %r11, 8), %rdi
    movsd   %xmm1, (%rdi)

    incq    %rdx
    jmp     .L_ax0_k
.L_ax0_j_next:
    incq    %rcx
    jmp     .L_ax0_j
.L_ax0_i_next:
    incq    %rax
    jmp     .L_ax0_i
.L_ax0_i_end:

    # r = b - tmp
    xorq    %rax, %rax
.L_r0:
    cmpq    %rsi, %rax
    jge     .L_r0_end
    lea     (%rbx, %rax, 8), %rdi
    movsd   (%rdi), %xmm0
    lea     (%r9, %rax, 8), %rdi
    movsd   (%rdi), %xmm1
    subsd   %xmm1, %xmm0
    lea     (%r11, %rax, 8), %rdi
    movsd   %xmm0, (%rdi)
    incq    %rax
    jmp     .L_r0
.L_r0_end:

    # p = r
    xorq    %rax, %rax
.L_p0:
    cmpq    %rsi, %rax
    jge     .L_p0_end
    lea     (%r11, %rax, 8), %rdi
    movsd   (%rdi), %xmm0
    lea     (%r8, %rax, 8), %rdi
    movsd   %xmm0, (%rdi)
    incq    %rax
    jmp     .L_p0
.L_p0_end:

    # r_dot = r^T r
    xorps   %xmm0, %xmm0
    xorq    %rax, %rax
.L_rdot0:
    cmpq    %rsi, %rax
    jge     .L_rdot0_end
    lea     (%r11, %rax, 8), %rdi
    movsd   (%rdi), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .L_rdot0
.L_rdot0_end:
    movsd   %xmm0, 8(%rsp)    # save r_dot at [rsp+8]

    # Iteration loop
    movq    %rbp, %rax        # iterator counter
.L_iter:
    testq   %rax, %rax
    jz      .L_iter_end

    # A*p into tmp (r9)
    xorq    %rcx, %rcx        # i = 0
.L_ap_i:
    cmpq    %r13, %rcx
    jge     .L_ap_i_end
    xorq    %rdx, %rdx        # j = 0
.L_ap_j:
    cmpq    %r14, %rdx
    jge     .L_ap_i_next
    xorq    %r11, %r11        # k = 0
.L_ap_k:
    cmpq    %r15, %r11
    jge     .L_ap_j_next

    # linear index
    movq    %rcx, %r12
    imulq   %r14, %r12
    addq    %rdx, %r12
    imulq   %r15, %r12
    addq    %r11, %r12

    # Load p[i,j,k]
    lea     (%r8, %r12, 8), %rdi
    movsd   (%rdi), %xmm0
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1

    # Subtract p[i-1,j,k]
    testq   %rcx, %rcx
    jz      .L_ap_nl
    subq    %r10, %r12
    lea     (%r8, %r12, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    addq    %r10, %r12
.L_ap_nl:
    # Subtract p[i+1,j,k]
    cmpq    %r13, %rcx
    jge     .L_ap_nr
    incq    %r12
    lea     (%r8, %r12, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    decq    %r12
.L_ap_nr:
    # Subtract p[i,j-1,k]
    testq   %rdx, %rdx
    jz      .L_ap_nd
    subq    %r15, %r12
    lea     (%r8, %r12, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    addq    %r15, %r12
.L_ap_nd:
    # Subtract p[i,j+1,k]
    cmpq    %r14, %rdx
    jge     .L_ap_nu
    incq    %r12
    lea     (%r8, %r12, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    decq    %r12
.L_ap_nu:
    # Subtract p[i,j,k-1]
    testq   %r11, %r11
    jz      .L_ap_nb
    decq    %r12
    lea     (%r8, %r12, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    incq    %r12
.L_ap_nb:
    # Subtract p[i,j,k+1]
    cmpq    %r15, %r11
    jge     .L_ap_nf
    incq    %r12
    lea     (%r8, %r12, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    decq    %r12
.L_ap_nf:
    # Store
    lea     (%r9, %r12, 8), %rdi
    movsd   %xmm1, (%rdi)

    incq    %r11
    jmp     .L_ap_k
.L_ap_j_next:
    incq    %rdx
    jmp     .L_ap_j
.L_ap_i_next:
    incq    %rcx
    jmp     .L_ap_i
.L_ap_i_end:

    # p^T A p
    xorps   %xmm1, %xmm1
    xorq    %rax, %rax
.L_pAp:
    cmpq    %rsi, %rax
    jge     .L_pAp_end
    lea     (%r8, %rax, 8), %rdi
    movsd   (%rdi), %xmm2
    lea     (%r9, %rax, 8), %rdi
    movsd   (%rdi), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    incq    %rax
    jmp     .L_pAp
.L_pAp_end:

    # alpha = r_dot / (p^T A p)
    movsd   8(%rsp), %xmm0
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 16(%rsp)   # save alpha at [rsp+16]

    # x += alpha*p, r -= alpha*tmp
    xorq    %rax, %rax
.L_update:
    cmpq    %rsi, %rax
    jge     .L_update_end
    movsd   16(%rsp), %xmm0
    lea     (%r8, %rax, 8), %rdi
    movsd   (%rdi), %xmm1
    mulsd   %xmm0, %xmm1
    lea     (%r12, %rax, 8), %rdi
    movsd   (%rdi), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdi)

    lea     (%r9, %rax, 8), %rdi
    movsd   (%rdi), %xmm1
    mulsd   %xmm0, %xmm1
    lea     (%r11, %rax, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdi)
    incq    %rax
    jmp     .L_update
.L_update_end:

    # new r_dot
    xorps   %xmm0, %xmm0
    xorq    %rax, %rax
.L_nrdot:
    cmpq    %rsi, %rax
    jge     .L_nrdot_end
    lea     (%r11, %rax, 8), %rdi
    movsd   (%rdi), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .L_nrdot
.L_nrdot_end:
    movsd   %xmm0, 24(%rsp)   # save new_r_dot at [rsp+24]

    # beta = new_r_dot / old_r_dot
    movsd   8(%rsp), %xmm1
    movsd   24(%rsp), %xmm0
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%rsp)   # save beta at [rsp+32]

    # p = r + beta*p
    xorq    %rax, %rax
.L_pupdate:
    cmpq    %rsi, %rax
    jge     .L_pupdate_end
    movsd   32(%rsp), %xmm0
    lea     (%r8, %rax, 8), %rdi
    movsd   (%rdi), %xmm1
    mulsd   %xmm0, %xmm1
    lea     (%r11, %rax, 8), %rdi
    movsd   (%rdi), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdi)
    incq    %rax
    jmp     .L_pupdate
.L_pupdate_end:

    # Update r_dot: new_r_dot becomes old r_dot for next iteration
    movsd   24(%rsp), 8(%rsp)

    decq    %rax
    jmp     .L_iter
.L_iter_end:

    # Return r^T r (which is at 8(%rsp))
    movsd   8(%rsp), %xmm0

    addq    $72, %rsp

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %rbp
    popq    %rbx

    ret

    .size cg, .-cg
