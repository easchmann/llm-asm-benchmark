/* gesummv: y = alpha*A*x + beta*B*x
 *
 * System V AMD64 arguments:
 *   rdi  = n
 *   xmm0 = alpha
 *   xmm1 = beta
 *   rsi  = A   (n x n, row major)
 *   rdx  = B   (n x n, row major)
 *   rcx  = tmp (scratch, unused here)
 *   r8   = x
 *   r9   = y
 *
 * call-id: 507912
 */

        .text
        .globl  gesummv
        .type   gesummv,@function
gesummv:
        pushq   %rbx

        vmovapd %xmm0, %xmm14           /* alpha */
        vmovapd %xmm1, %xmm15           /* beta  */

        testq   %rdi, %rdi
        jle     .Ldone

        movq    %rdi, %r10
        shlq    $3, %r10                /* r10 = n*8 = row stride in bytes */

        movq    %r10, %rcx
        andq    $-32, %rcx              /* rcx = byte limit for 4-wide loop */
        movq    %r10, %rbx
        andq    $-64, %rbx              /* rbx = byte limit for 8-wide loop */

        movq    %rdi, %r11              /* row counter */

.Lrow:
        vxorpd  %ymm2, %ymm2, %ymm2     /* acc A (lo) */
        vxorpd  %ymm3, %ymm3, %ymm3     /* acc B (lo) */
        vxorpd  %ymm4, %ymm4, %ymm4     /* acc A (hi) */
        vxorpd  %ymm5, %ymm5, %ymm5     /* acc B (hi) */
        xorl    %eax, %eax              /* j offset in bytes */

        testq   %rbx, %rbx
        jz      .Lafter8

.Lvec8:
        vmovupd (%r8,%rax), %ymm6
        vmovupd 32(%r8,%rax), %ymm7
        vmovupd (%rsi,%rax), %ymm8
        vmovupd 32(%rsi,%rax), %ymm9
        vmovupd (%rdx,%rax), %ymm10
        vmovupd 32(%rdx,%rax), %ymm11
        vmulpd  %ymm6, %ymm8, %ymm8
        vmulpd  %ymm7, %ymm9, %ymm9
        vmulpd  %ymm6, %ymm10, %ymm10
        vmulpd  %ymm7, %ymm11, %ymm11
        vaddpd  %ymm8, %ymm2, %ymm2
        vaddpd  %ymm9, %ymm4, %ymm4
        vaddpd  %ymm10, %ymm3, %ymm3
        vaddpd  %ymm11, %ymm5, %ymm5
        addq    $64, %rax
        cmpq    %rbx, %rax
        jb      .Lvec8

.Lafter8:
        vaddpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm5, %ymm3, %ymm3

        cmpq    %rcx, %rax
        jae     .Lafter4

.Lvec4:
        vmovupd (%r8,%rax), %ymm6
        vmovupd (%rsi,%rax), %ymm8
        vmovupd (%rdx,%rax), %ymm10
        vmulpd  %ymm6, %ymm8, %ymm8
        vmulpd  %ymm6, %ymm10, %ymm10
        vaddpd  %ymm8, %ymm2, %ymm2
        vaddpd  %ymm10, %ymm3, %ymm3
        addq    $32, %rax
        cmpq    %rcx, %rax
        jb      .Lvec4

.Lafter4:
        /* horizontal reduction of ymm2 and ymm3 into scalars */
        vextractf128 $1, %ymm2, %xmm6
        vaddpd  %xmm6, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm6
        vaddsd  %xmm6, %xmm2, %xmm2

        vextractf128 $1, %ymm3, %xmm7
        vaddpd  %xmm7, %xmm3, %xmm3
        vunpckhpd %xmm3, %xmm3, %xmm7
        vaddsd  %xmm7, %xmm3, %xmm3

        cmpq    %r10, %rax
        jae     .Lstore

.Ltail:
        vmovsd  (%r8,%rax), %xmm6
        vmovsd  (%rsi,%rax), %xmm8
        vmovsd  (%rdx,%rax), %xmm10
        vmulsd  %xmm6, %xmm8, %xmm8
        vmulsd  %xmm6, %xmm10, %xmm10
        vaddsd  %xmm8, %xmm2, %xmm2
        vaddsd  %xmm10, %xmm3, %xmm3
        addq    $8, %rax
        cmpq    %r10, %rax
        jb      .Ltail

.Lstore:
        vmulsd  %xmm14, %xmm2, %xmm2    /* alpha * (A*x)_i */
        vmulsd  %xmm15, %xmm3, %xmm3    /* beta  * (B*x)_i */
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%r9)

        addq    $8, %r9
        addq    %r10, %rsi
        addq    %r10, %rdx
        decq    %r11
        jnz     .Lrow

.Ldone:
        vzeroupper
        popq    %rbx
        ret

        .size   gesummv,.-gesummv
        .section .note.GNU-stack,"",@progbits
