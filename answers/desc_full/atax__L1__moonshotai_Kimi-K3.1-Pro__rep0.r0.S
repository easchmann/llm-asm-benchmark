        .text
        .globl  atax
        .type   atax, @function
atax:
        /* r11 = current row of A, rdx = n rounded down to a multiple of 4 */
        movq    %rdx, %r11
        movq    %rsi, %rdx
        andq    $-4, %rdx

        /* Zero y. */
        vxorpd  %ymm0, %ymm0, %ymm0
        xorl    %eax, %eax
.Lzero_vector:
        cmpq    %rdx, %rax
        jae     .Lzero_tail
        vmovupd %ymm0, (%r8,%rax,8)
        addq    $4, %rax
        jmp     .Lzero_vector
.Lzero_tail:
        cmpq    %rsi, %rax
        jae     .Lzero_done
        vmovsd  %xmm0, (%r8,%rax,8)
        incq    %rax
        jmp     .Lzero_tail

.Lzero_done:
        xorl    %r10d, %r10d           /* i = 0 */

.Lrow_loop:
        /* Compute tmp[i] = dot(A[i,:], x). */
        vxorpd  %ymm0, %ymm0, %ymm0
        xorl    %eax, %eax
.Ldot_vector:
        cmpq    %rdx, %rax
        jae     .Ldot_reduce
        vmovupd (%r11,%rax,8), %ymm1
        vmulpd  (%rcx,%rax,8), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $4, %rax
        jmp     .Ldot_vector

.Ldot_reduce:
        vextracti128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

.Ldot_tail:
        cmpq    %rsi, %rax
        jae     .Ldot_done
        vmovsd  (%r11,%rax,8), %xmm1
        vmulsd  (%rcx,%rax,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %rax
        jmp     .Ldot_tail

.Ldot_done:
        vmovsd  %xmm0, (%r9,%r10,8)
        vbroadcastsd %xmm0, %ymm2

        /* y[j] += A[i][j] * tmp[i]. */
        xorl    %eax, %eax
.Lupdate_vector:
        cmpq    %rdx, %rax
        jae     .Lupdate_tail
        vmovupd (%r11,%rax,8), %ymm1
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  (%r8,%rax,8), %ymm1, %ymm1
        vmovupd %ymm1, (%r8,%rax,8)
        addq    $4, %rax
        jmp     .Lupdate_vector

.Lupdate_tail:
        cmpq    %rsi, %rax
        jae     .Lrow_done
        vmovsd  (%r11,%rax,8), %xmm1
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  (%r8,%rax,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%r8,%rax,8)
        incq    %rax
        jmp     .Lupdate_tail

.Lrow_done:
        leaq    (%r11,%rsi,8), %r11
        incq    %r10
        cmpq    %rdi, %r10
        jb      .Lrow_loop

        vzeroupper
        ret
        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
