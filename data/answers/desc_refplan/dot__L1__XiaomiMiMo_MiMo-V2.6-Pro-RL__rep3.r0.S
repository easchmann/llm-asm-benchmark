        .text
        .globl  dot
        .type   dot, @function
dot:
        /* n in rdi, x in rsi, y in rdx, result in xmm0 (System V) */
        mov     %rdi, %rax
        and     $-4, %rax            /* rax = n & ~3 : vector loop bound */

        vxorpd  %ymm0, %ymm0, %ymm0  /* four-lane accumulator = 0.0 */
        xor     %ecx, %ecx           /* i = 0 */

        .p2align 4
.Lvec:
        cmp     %rax, %rcx
        jae     .Lvec_end

        vmovupd (%rsi, %rcx, 8), %ymm1      /* x[i..i+3] */
        vmulpd  (%rdx, %rcx, 8), %ymm1, %ymm1  /* * y[i..i+3] */
        vaddpd  %ymm1, %ymm0, %ymm0         /* accumulate */

        add     $4, %rcx
        jmp     .Lvec

.Lvec_end:
        /* horizontal reduction of ymm0 into the low lane of xmm0 */
        vextractf128  $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0         /* 2 lanes left */
        vhaddpd %xmm0, %xmm0, %xmm0         /* low lane = total sum */

        .p2align 4
.Lsca:
        cmp     %rdi, %rcx
        jae     .Ldone

        vmovsd  (%rsi, %rcx, 8), %xmm1
        vmulsd  (%rdx, %rcx, 8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        inc     %rcx
        jmp     .Lsca

.Ldone:
        vzeroupper                  /* does not disturb xmm0 */
        ret
        .size   dot, .-dot

        .section        .note.GNU-stack,"",@progbits
