/*
 * Conjugate Gradient for 3D 7-point Laplacian with zero Dirichlet BC.
 * GNU assembler, AT&T syntax, x86-64, System V ABI.
 * Uses AVX2 for vector operations (dot products, AXPY).
 * Stencil application is scalar.
 */

.text
.align 16
.globl cg
.type cg, @function
cg:
    /* ---------- Prologue: save callee-saved registers ---------- */
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    /* ---------- Load arguments ---------- */
    /* RDI=nx, RSI=ny, RDX=nz, RCX=iters, R8=b, R9=x, [RSP+56]=work (after 6 pushes) */
    mov    %rdi, %rbx           # nx
    mov    %rsi, %rbp           # ny
    mov    %rdx, %r12           # nz
    mov    56(%rsp), %r15       # work
    mov    %r8, %r13            # b (temporarily in r13)
    mov    %r9, %r14            # x

    /* ---------- Allocate stack locals (96 bytes) ---------- */
    sub    $96, %rsp
    /* Stack layout (relative to %rsp after subtraction):
     *  0(%rsp)  = rTr
     *  8(%rsp)  = iters
     * 16(%rsp)  = b_ptr
     * 24(%rsp)  = alpha
     * 32(%rsp)  = beta / -alpha
     * 40(%rsp)  = rTr_new
     * 48(%rsp)  = pTAp
     * 56(%rsp)  = saved r8
     * 64(%rsp)  = saved r9
     * 72(%rsp)  = saved r10
     * 80(%rsp)  = saved r11
     * 88(%rsp)  = unused (padding)
     */
    mov    %rcx, 8(%rsp)        # save iters
    mov    %r13, 16(%rsp)       # save b_ptr

    /* ---------- Compute N = nx*ny*nz, strides ---------- */
    mov    %rbx, %rax
    mul    %rbp                 # rax = nx*ny
    mul    %r12                 # rax = nx*ny*nz
    mov    %rax, %r10           # N (elements)

    /* stride_i_bytes = ny * nz * 8 */
    mov    %rbp, %rax
    mul    %r12                 # rax = ny*nz
    shl    $3, %rax             # *8
    mov    %rax, %r13           # stride_i_bytes

    /* ---------- Pointers to work arrays ---------- */
    mov    %r15, %r8            # r_ptr = work
    lea    (%r15,%r10,8), %r9   # p_ptr = work + N*8
    lea    (%r15,%r10,8), %r11  # Ap_ptr = work + 2*N*8
    add    %r10, %r11

    /* ---------- Load constant 6.0 into xmm6 ---------- */
    vmovsd six_rip(%rip), %xmm6

    /* ============================================================
     * Helper macros (expanded inline)
     * ============================================================ */

    /* Macro: VDOT ptr1 ptr2 n -> result in xmm0 */
    .macro VDOT ptr1 ptr2 n
        mov    \n, %rcx
        mov    \ptr1, %rsi
        mov    \ptr2, %rdi
        vxorpd %ymm0, %ymm0, %ymm0
        vxorpd %ymm1, %ymm1, %ymm1
        vxorpd %ymm2, %ymm2, %ymm2
        vxorpd %ymm3, %ymm3, %ymm3
        shr    $2, %rcx
        jz     99f
    1:  vmovupd (%rsi), %ymm4
        vmovupd (%rdi), %ymm5
        vmulpd %ymm4, %ymm5, %ymm4
        vaddpd %ymm4, %ymm0, %ymm0
        add    $32, %rsi
        add    $32, %rdi
        dec    %rcx
        jnz    1b
    99: vextractf128 $1, %ymm0, %xmm1
        vaddpd %xmm1, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0
        /* tail */
        mov    \n, %rcx
        and    $3, %rcx
        jz     98f
        mov    \ptr1, %rsi
        mov    \ptr2, %rdi
        lea    (%rsi,%rcx,8), %rsi
        lea    (%rdi,%rcx,8), %rdi
        neg    %rcx
    2:  vmovsd (%rsi,%rcx,8), %xmm1
        vmovsd (%rdi,%rcx,8), %xmm2
        vmulsd %xmm1, %xmm2, %xmm1
        vaddsd %xmm1, %xmm0, %xmm0
        inc    %rcx
        jnz    2b
    98:
    .endm

    /* Macro: VAXPY alpha_mem x y n -> y += alpha * x */
    .macro VAXPY alpha_mem x y n
        vbroadcastsd \alpha_mem, %ymm0
        mov    \n, %rcx
        mov    \x, %rsi
        mov    \y, %rdi
        shr    $2, %rcx
        jz     99f
    1:  vmovupd (%rsi), %ymm1
        vmulpd %ymm0, %ymm1, %ymm1
        vaddpd (%rdi), %ymm1, %ymm1
        vmovupd %ymm1, (%rdi)
        add    $32, %rsi
        add    $32, %rdi
        dec    %rcx
        jnz    1b
    99: mov    \n, %rcx
        and    $3, %rcx
        jz     98f
        lea    (%rsi,%rcx,8), %rsi
        lea    (%rdi,%rcx,8), %rdi
        neg    %rcx
    2:  vmovsd (%rsi,%rcx,8), %xmm1
        vmulsd %xmm0, %xmm1, %xmm1
        vaddsd (%rdi,%rcx,8), %xmm1, %xmm1
        vmovsd %xmm1, (%rdi,%rcx,8)
        inc    %rcx
        jnz    2b
    98:
    .endm

    /* Macro: VCOPY src dst n */
    .macro VCOPY src dst n
        mov    \n, %rcx
        mov    \src, %rsi
        mov    \dst, %rdi
        shr    $2, %rcx
        jz     99f
    1:  vmovupd (%rsi), %ymm0
        vmovupd %ymm0, (%rdi)
        add    $32, %rsi
        add    $32, %rdi
        dec    %rcx
        jnz    1b
    99: mov    \n, %rcx
        and    $3, %rcx
        jz     98f
        lea    (%rsi,%rcx,8), %rsi
        lea    (%rdi,%rcx,8), %rdi
        neg    %rcx
    2:  vmovsd (%rsi,%rcx,8), %xmm0
        vmovsd %xmm0, (%rdi,%rcx,8)
        inc    %rcx
        jnz    2b
    98:
    .endm

    /* Macro: VSUB dst src n -> dst -= src */
    .macro VSUB dst src n
        mov    \n, %rcx
        mov    \dst, %rdi
        mov    \src, %rsi
        shr    $2, %rcx
        jz     99f
    1:  vmovupd (%rdi), %ymm0
        vsubpd (%rsi), %ymm0, %ymm0
        vmovupd %ymm0, (%rdi)
        add    $32, %rdi
        add    $32, %rsi
        dec    %rcx
        jnz    1b
    99: mov    \n, %rcx
        and    $3, %rcx
        jz     98f
        lea    (%rdi,%rcx,8), %rdi
        lea    (%rsi,%rcx,8), %rsi
        neg    %rcx
    2:  vmovsd (%rdi,%rcx,8), %xmm0
        vsubsd (%rsi,%rcx,8), %xmm0, %xmm0
        vmovsd %xmm0, (%rdi,%rcx,8)
        inc    %rcx
        jnz    2b
    98:
    .endm

    /* ============================================================
     * Main CG algorithm
     * ============================================================ */

    /* Step 1: r = b - A*x */
    /* Compute Ap = A*x */
    mov    %r14, %rsi           # src = x
    mov    %r11, %rdi           # dst = Ap
    /* save r8,r9,r10,r11 */
    mov    %r8, 56(%rsp)
    mov    %r9, 64(%rsp)
    mov    %r10, 72(%rsp)
    mov    %r11, 80(%rsp)
    call   apply_A
    mov    56(%rsp), %r8
    mov    64(%rsp), %r9
    mov    72(%rsp), %r10
    mov    80(%rsp), %r11

    /* r = b */
    VCOPY  16(%rsp), %r8, %r10  # r = b (b_ptr at 16(%rsp), N in r10)
    /* r -= Ap */
    VSUB   %r8, %r11, %r10      # r -= Ap (r in r8, Ap in r11)
    /* p = r */
    VCOPY  %r8, %r9, %r10       # p = r (p_ptr in r9)
    /* rTr = dot(r, r) */
    VDOT   %r8, %r8, %r10
    vmovsd %xmm0, (%rsp)        # save rTr

    /* Load iters */
    mov    8(%rsp), %rcx        # iters
    test   %rcx, %rcx
    jz     cg_end               # if iters==0, skip loop

    /* Main CG loop */
cg_loop:
    /* Ap = A * p */
    mov    %r9, %rsi            # src = p
    mov    %r11, %rdi           # dst = Ap
    /* save r8,r9,r10,r11 */
    mov    %r8, 56(%rsp)
    mov    %r9, 64(%rsp)
    mov    %r10, 72(%rsp)
    mov    %r11, 80(%rsp)
    call   apply_A
    mov    56(%rsp), %r8
    mov    64(%rsp), %r9
    mov    72(%rsp), %r10
    mov    80(%rsp), %r11

    /* pTAp = dot(p, Ap) */
    VDOT   %r9, %r11, %r10
    vmovsd %xmm0, 48(%rsp)      # save pTAp

    /* alpha = rTr / pTAp */
    vmovsd (%rsp), %xmm0        # rTr
    vdivsd 48(%rsp), %xmm0, %xmm0  # alpha
    vmovsd %xmm0, 24(%rsp)      # save alpha

    /* x += alpha * p */
    VAXPY  24(%rsp), %r9, %r14, %r10  # x = x + alpha*p (x in r14)

    /* r -= alpha * Ap : we do r += (-alpha)*Ap */
    vmovsd 24(%rsp), %xmm0
    vxorpd sign_mask_rip(%rip), %xmm0, %xmm0  # -alpha
    vmovsd %xmm0, 32(%rsp)                # save -alpha
    VAXPY  32(%rsp), %r11, %r8, %r10      # r += (-alpha)*Ap

    /* rTr_new = dot(r, r) */
    VDOT   %r8, %r8, %r10
    vmovsd %xmm0, 40(%rsp)      # save rTr_new

    /* beta = rTr_new / rTr */
    vmovsd 40(%rsp), %xmm0
    vdivsd (%rsp), %xmm0, %xmm0
    vmovsd %xmm0, 32(%rsp)      # save beta (reuse -alpha slot)

    /* p = r + beta * p */
    VCOPY  %r9, %r11, %r10      # Ap = old p (save old p in Ap)
    VCOPY  %r8, %r9, %r10       # p = r
    VAXPY  32(%rsp), %r11, %r9, %r10  # p += beta * old_p

    /* rTr = rTr_new */
    vmovsd 40(%rsp), %xmm0
    vmovsd %xmm0, (%rsp)

    /* decrement iters */
    dec    %rcx
    jnz    cg_loop

cg_end:
    /* Return rTr in xmm0 */
    vmovsd (%rsp), %xmm0

    /* Epilogue */
    add    $96, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

/* ============================================================
 * apply_A: Computes dst = A * src (7-point Laplacian with zero Dirichlet BC).
 * Arguments: rsi = src, rdi = dst
 * Uses globals: rbx=nx, rbp=ny, r12=nz, r13=stride_i_bytes
 * Clobbers: rax, rcx, rdx, r8, r9, r10, r11, xmm0, xmm1, xmm2
 * ============================================================ */
.align 16
apply_A:
    xor    %rax, %rax                 # i = 0
apply_A_i_loop:
    cmp    %rbx, %rax
    jge    apply_A_i_end
    xor    %rcx, %rcx                 # j = 0
apply_A_j_loop:
    cmp    %rbp, %rcx
    jge    apply_A_j_end
    /* Compute base element index: idx = (i*ny + j)*nz */
    mov    %rax, %r8
    imul   %rbp, %r8                  # i*ny
    add    %rcx, %r8                  # i*ny + j
    imul   %r12, %r8                  # *nz
    /* base byte pointers */
    lea    (%rsi,%r8,8), %r8          # src_base (addr of k=0)
    lea    (%rdi,%r8,8), %r9          # dst_base
    /* stride_j_bytes = nz * 8 */
    mov    %r12, %r10
    shl    $3, %r10                   # r10 = stride_j_bytes
    /* k loop */
    xor    %rdx, %rdx
apply_A_k_loop:
    cmp    %r12, %rdx
    jge    apply_A_k_end
    /* Load center */
    vmovsd (%r8,%rdx,8), %xmm0
    movapd %xmm0, %xmm1
    mulsd  %xmm6, %xmm1               # 6*center
    /* i-1 neighbor */
    test   %rax, %rax
    jz     1f
    lea    (%r8,%rdx,8), %r11         # addr of (i,j,k)
    sub    %r13, %r11                 # - stride_i -> (i-1,j,k)
    vmovsd (%r11), %xmm2
    subsd  %xmm2, %xmm1
1:
    /* i+1 neighbor */
    mov    %rax, %r11
    inc    %r11
    cmp    %rbx, %r11
    jge    2f
    lea    (%r8,%rdx,8), %r11
    add    %r13, %r11                 # + stride_i -> (i+1,j,k)
    vmovsd (%r11), %xmm2
    subsd  %xmm2, %xmm1
2:
    /* j-1 neighbor */
    test   %rcx, %rcx
    jz     3f
    lea    (%r8,%rdx,8), %r11
    sub    %r10, %r11                 # - stride_j -> (i,j-1,k)
    vmovsd (%r11), %xmm2
    subsd  %xmm2, %xmm1
3:
    /* j+1 neighbor */
    mov    %rcx, %r11
    inc    %r11
    cmp    %rbp, %r11
    jge    4f
    lea    (%r8,%rdx,8), %r11
    add    %r10, %r11                 # + stride_j -> (i,j+1,k)
    vmovsd (%r11), %xmm2
    subsd  %xmm2, %xmm1
4:
    /* k-1 neighbor */
    test   %rdx, %rdx
    jz     5f
    vmovsd -8(%r8,%rdx,8), %xmm2
    subsd  %xmm2, %xmm1
5:
    /* k+1 neighbor */
    mov    %rdx, %r11
    inc    %r11
    cmp    %r12, %r11
    jge    6f
    vmovsd 8(%r8,%rdx,8), %xmm2
    subsd  %xmm2, %xmm1
6:
    vmovsd %xmm1, (%r9,%rdx,8)
    inc    %rdx
    jmp    apply_A_k_loop
apply_A_k_end:
    inc    %rcx
    jmp    apply_A_j_loop
apply_A_j_end:
    inc    %rax
    jmp    apply_A_i_loop
apply_A_i_end:
    ret

/* ============================================================
 * Constants in .rodata
 * ============================================================ */
.section .rodata
.align 8
six_rip:
    .long 0x00000000
    .long 0x40180000          # 6.0 as double
sign_mask_rip:
    .long 0x00000000
    .long 0x80000000          # sign bit for negation

.section .text
.size cg, .-cg
