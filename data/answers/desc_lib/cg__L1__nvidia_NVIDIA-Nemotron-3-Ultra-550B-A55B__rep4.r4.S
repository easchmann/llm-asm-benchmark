.section .rodata
.align 16
LC6: .double 6.0
LC_NEG: .double -0.0, -0.0   // sign bit mask for negation (128-bit)

.section .text
.globl cg
.type cg, @function

// Macro: dot_product len, src1, src2, result_xmm
// Computes dot product of two double arrays of length len.
// Result returned in result_xmm (low 64 bits).
// Clobbers: rsi, rdi, rax, rcx, ymm0-ymm2, xmm1, xmm2.
.macro dot_product len src1 src2 result
    movq \src1, %rsi
    movq \src2, %rdi
    movq \len, %rax
    vxorpd %ymm0, %ymm0, %ymm0
    movq %rax, %rcx
    shrq $2, %rcx            // len / 4
    testq %rcx, %rcx
    jz .L_dp_scalar\@
.L_dp_vec\@:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdi), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $32, %rsi
    addq $32, %rdi
    decq %rcx
    jnz .L_dp_vec\@
.L_dp_scalar\@:
    // Horizontal sum of ymm0 (4 doubles) -> xmm0[0]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    // Scalar remainder
    movq %rax, %rcx
    andq $3, %rcx
    testq %rcx, %rcx
    jz .L_dp_done\@
.L_dp_scalar_loop\@:
    movq (%rsi), %xmm1
    movq (%rdi), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    addq $8, %rsi
    addq $8, %rdi
    decq %rcx
    jnz .L_dp_scalar_loop\@
.L_dp_done\@:
    vmovapd %xmm0, \result
.endm

// Macro: axpy len, alpha_xmm, x_ptr, y_ptr
// y = y + alpha * x
// Clobbers: rsi, rdi, rax, rcx, ymm0-ymm2, xmm1, xmm2.
.macro axpy len alpha x_ptr y_ptr
    movq \x_ptr, %rsi
    movq \y_ptr, %rdi
    movq \len, %rax
    vbroadcastsd \alpha, %ymm0
    movq %rax, %rcx
    shrq $2, %rcx
    testq %rcx, %rcx
    jz .L_axpy_scalar\@
.L_axpy_vec\@:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdi), %ymm2
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi)
    addq $32, %rsi
    addq $32, %rdi
    decq %rcx
    jnz .L_axpy_vec\@
.L_axpy_scalar\@:
    movq %rax, %rcx
    andq $3, %rcx
    testq %rcx, %rcx
    jz .L_axpy_done\@
.L_axpy_scalar_loop\@:
    movq (%rsi), %xmm1
    movq (%rdi), %xmm2
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd %xmm1, %xmm2, %xmm2
    movq %xmm2, (%rdi)
    addq $8, %rsi
    addq $8, %rdi
    decq %rcx
    jnz .L_axpy_scalar_loop\@
.L_axpy_done\@:
.endm

// Macro: copy len, src, dst
// dst = src
// Clobbers: rsi, rdi, rax, rcx, ymm0, xmm0.
.macro copy len src dst
    movq \src, %rsi
    movq \dst, %rdi
    movq \len, %rax
    movq %rax, %rcx
    shrq $2, %rcx
    testq %rcx, %rcx
    jz .L_copy_scalar\@
.L_copy_vec\@:
    vmovupd (%rsi), %ymm0
    vmovupd %ymm0, (%rdi)
    addq $32, %rsi
    addq $32, %rdi
    decq %rcx
    jnz .L_copy_vec\@
.L_copy_scalar\@:
    movq %rax, %rcx
    andq $3, %rcx
    testq %rcx, %rcx
    jz .L_copy_done\@
.L_copy_scalar_loop\@:
    movq (%rsi), %xmm0
    movq %xmm0, (%rdi)
    addq $8, %rsi
    addq $8, %rdi
    decq %rcx
    jnz .L_copy_scalar_loop\@
.L_copy_done\@:
.endm

// Macro: subtract len, src1, src2, dst
// dst = src1 - src2
// Clobbers: rsi, rdi, rdx, rax, rcx, ymm0, ymm1, xmm0, xmm1.
.macro subtract len src1 src2 dst
    movq \src1, %rsi
    movq \src2, %rdi
    movq \dst, %rdx
    movq \len, %rax
    movq %rax, %rcx
    shrq $2, %rcx
    testq %rcx, %rcx
    jz .L_sub_scalar\@
.L_sub_vec\@:
    vmovupd (%rsi), %ymm0
    vmovupd (%rdi), %ymm1
    vsubpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)
    addq $32, %rsi
    addq $32, %rdi
    addq $32, %rdx
    decq %rcx
    jnz .L_sub_vec\@
.L_sub_scalar\@:
    movq %rax, %rcx
    andq $3, %rcx
    testq %rcx, %rcx
    jz .L_sub_done\@
.L_sub_scalar_loop\@:
    movq (%rsi), %xmm0
    movq (%rdi), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    movq %xmm0, (%rdx)
    addq $8, %rsi
    addq $8, %rdi
    addq $8, %rdx
    decq %rcx
    jnz .L_sub_scalar_loop\@
.L_sub_done\@:
.endm

// Macro: scale_add len, beta_xmm, src1, src2, dst
// dst = src1 + beta * src2
// Clobbers: rsi, rdi, rdx, rax, rcx, ymm0-ymm2, xmm1, xmm2.
.macro scale_add len beta src1 src2 dst
    movq \src1, %rsi
    movq \src2, %rdi
    movq \dst, %rdx
    movq \len, %rax
    vbroadcastsd \beta, %ymm0
    movq %rax, %rcx
    shrq $2, %rcx
    testq %rcx, %rcx
    jz .L_sa_scalar\@
.L_sa_vec\@:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdi), %ymm2
    vmulpd %ymm0, %ymm2, %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx)
    addq $32, %rsi
    addq $32, %rdi
    addq $32, %rdx
    decq %rcx
    jnz .L_sa_vec\@
.L_sa_scalar\@:
    movq %rax, %rcx
    andq $3, %rcx
    testq %rcx, %rcx
    jz .L_sa_done\@
.L_sa_scalar_loop\@:
    movq (%rsi), %xmm1
    movq (%rdi), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    movq %xmm2, (%rdx)
    addq $8, %rsi
    addq $8, %rdi
    addq $8, %rdx
    decq %rcx
    jnz .L_sa_scalar_loop\@
.L_sa_done\@:
.endm

// Macro: compute_A src, dst
// Computes A(src) -> dst using 7-point stencil.
// Expects: rbx = nx, rbp = ny, r12 = nz.
// Clobbers: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, xmm0, xmm1.
.macro compute_A src dst
    movq \src, %rdi
    movq \dst, %rsi

    // ny_nz = ny * nz
    movq %rbp, %rax
    imulq %r12, %rax
    movq %rax, %r8

    xorq %rax, %rax           // i = 0
.L_i_loop\@:
    cmpq %rbx, %rax
    jge .L_i_done\@

    xorq %rcx, %rcx           // j = 0
.L_j_loop\@:
    cmpq %rbp, %rcx
    jge .L_j_done\@

    // base = i*ny_nz + j*nz
    movq %rax, %rdx
    imulq %r8, %rdx           // rdx = i * ny_nz
    movq %rcx, %r9
    imulq %r12, %r9           // r9 = j * nz
    addq %r9, %rdx            // rdx = base index
    movq %rdx, %r9            // r9 = idx (will increment in k)
    xorq %r10, %r10           // k = 0
.L_k_loop\@:
    cmpq %r12, %r10
    jge .L_k_done\@

    movq (%rdi,%r9,8), %xmm0
    vmulsd LC6(%rip), %xmm0, %xmm0

    // i-1 neighbor
    testq %rax, %rax
    jz .L_no_im1\@
    movq %r9, %r11
    subq %r8, %r11
    movq (%rdi,%r11,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.L_no_im1\@:

    // i+1 neighbor
    movq %rbx, %r11
    decq %r11
    cmpq %rax, %r11
    jle .L_no_ip1\@
    movq %r9, %r11
    addq %r8, %r11
    movq (%rdi,%r11,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.L_no_ip1\@:

    // j-1 neighbor
    testq %rcx, %rcx
    jz .L_no_jm1\@
    movq %r9, %r11
    subq %r12, %r11
    movq (%rdi,%r11,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.L_no_jm1\@:

    // j+1 neighbor
    movq %rbp, %r11
    decq %r11
    cmpq %rcx, %r11
    jle .L_no_jp1\@
    movq %r9, %r11
    addq %r12, %r11
    movq (%rdi,%r11,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.L_no_jp1\@:

    // k-1 neighbor
    testq %r10, %r10
    jz .L_no_km1\@
    movq %r9, %r11
    decq %r11
    movq (%rdi,%r11,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.L_no_km1\@:

    // k+1 neighbor
    movq %r12, %r11
    decq %r11
    cmpq %r10, %r11
    jle .L_no_kp1\@
    movq %r9, %r11
    incq %r11
    movq (%rdi,%r11,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.L_no_kp1\@:

    movq %xmm0, (%rsi,%r9,8)

    incq %r9
    incq %r10
    jmp .L_k_loop\@

.L_k_done\@:
    incq %rcx
    jmp .L_j_loop\@

.L_j_done\@:
    incq %rax
    jmp .L_i_loop\@

.L_i_done\@:
.endm

cg:
    // Prologue: save callee-saved registers (GPRs only)
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Load 7th argument (work) from stack
    // After 6 pushes, stack offset to 7th arg is 56(%rsp)
    movq 56(%rsp), %r10       // work

    // Move arguments to callee-saved registers
    movq %rdi, %rbx           // nx
    movq %rsi, %rbp           // ny
    movq %rdx, %r12           // nz
    movq %rcx, %r13           // iters
    movq %r8, %r14            // b
    movq %r9, %r15            // x

    // Compute N = nx * ny * nz
    movq %rbx, %rax
    imulq %rbp, %rax
    imulq %r12, %rax
    movq %rax, %r11           // N

    // Set up work pointers
    // r = work, p = work + N, q = work + 2N
    movq %r10, %r9            // r_ptr
    leaq (%r10,%r11,8), %r10  // p_ptr
    leaq (%r10,%r11,8), %r8   // q_ptr

    // Allocate stack space for saving r8, r9, r10, r11 across compute_A
    subq $32, %rsp

    // ---- Initial residual: r = b - A(x) ----
    // Save pointers before compute_A
    movq %r8, 0(%rsp)
    movq %r9, 8(%rsp)
    movq %r10, 16(%rsp)
    movq %r11, 24(%rsp)
    compute_A %r15, %r9       // A(x) -> r
    // Restore pointers
    movq 0(%rsp), %r8
    movq 8(%rsp), %r9
    movq 16(%rsp), %r10
    movq 24(%rsp), %r11

    subtract %r11, %r14, %r9, %r9   // r = b - r
    copy %r11, %r9, %r10            // p = r
    dot_product %r11, %r9, %r9, %xmm3   // rr = r.r  (xmm3)

    // If iters == 0, return rr
    testq %r13, %r13
    jz .L_return

.L_iter_loop:
    // q = A(p)
    movq %r8, 0(%rsp)
    movq %r9, 8(%rsp)
    movq %r10, 16(%rsp)
    movq %r11, 24(%rsp)
    compute_A %r10, %r8       // A(p) -> q
    movq 0(%rsp), %r8
    movq 8(%rsp), %r9
    movq 16(%rsp), %r10
    movq 24(%rsp), %r11

    dot_product %r11, %r10, %r8, %xmm4   // pq = p.q  (xmm4)
    vdivsd %xmm4, %xmm3, %xmm4           // alpha = rr / pq  (xmm4)

    axpy %r11, %xmm4, %r10, %r15         // x = x + alpha * p

    // r = r - alpha * q  => r = r + (-alpha) * q
    vxorpd LC_NEG(%rip), %xmm4, %xmm5    // xmm5 = -alpha
    axpy %r11, %xmm5, %r8, %r9           // r = r + (-alpha)*q

    dot_product %r11, %r9, %r9, %xmm5    // rr_new = r.r  (xmm5)

    vdivsd %xmm3, %xmm5, %xmm5           // beta = rr_new / rr  (xmm5)

    scale_add %r11, %xmm5, %r9, %r10, %r10   // p = r + beta * p

    vmovapd %xmm5, %xmm3                 // rr = rr_new

    decq %r13
    jnz .L_iter_loop

.L_return:
    vmovapd %xmm3, %xmm0                 // return rr in xmm0

    // Clean up stack and restore callee-saved registers
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size cg, .-cg
