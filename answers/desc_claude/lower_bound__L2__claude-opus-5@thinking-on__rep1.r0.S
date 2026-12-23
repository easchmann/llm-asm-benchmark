        .text
        .globl  lower_bound
        .type   lower_bound, @function

/* void lower_bound(long n, const long *sorted, long q,
                    const long *keys, long *idx)
   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx            */

lower_bound:
        push    %rbx
        mov     %rdx, %r9               /* r9 = remaining queries */
        test    %r9, %r9
        jle     .Ldone

        cmp     $8, %r9
        jl      .Lscalar

/* ---------------- 8 queries at a time (AVX2) ---------------- */
.Lv8_loop:
        vmovdqu (%rcx), %ymm0                   /* keys[0..3]  */
        vmovdqu 32(%rcx), %ymm1                 /* keys[4..7]  */
        vpxor   %xmm2, %xmm2, %xmm2             /* base lo = 0 */
        vpxor   %xmm3, %xmm3, %xmm3             /* base hi = 0 */
        mov     %rdi, %r11                      /* len = n     */
        cmp     $1, %r11
        jle     .Lv8_fin

.Lv8_step:
        mov     %r11, %rdx
        shr     $1, %rdx                        /* half        */
        sub     %rdx, %r11                      /* len -= half */
        vmovq   %rdx, %xmm8
        vpbroadcastq %xmm8, %ymm8               /* half        */
        lea     -1(%rdx), %rax
        vmovq   %rax, %xmm9
        vpbroadcastq %xmm9, %ymm9               /* half-1      */
        vpaddq  %ymm9, %ymm2, %ymm10            /* probe idx lo */
        vpaddq  %ymm9, %ymm3, %ymm11            /* probe idx hi */
        vpcmpeqd %ymm12, %ymm12, %ymm12
        vpcmpeqd %ymm13, %ymm13, %ymm13
        vpxor   %xmm4, %xmm4, %xmm4
        vpxor   %xmm5, %xmm5, %xmm5
        vpgatherqq %ymm12, (%rsi,%ymm10,8), %ymm4
        vpgatherqq %ymm13, (%rsi,%ymm11,8), %ymm5
        vpcmpgtq %ymm4, %ymm0, %ymm6            /* key > val ? -1 : 0 */
        vpcmpgtq %ymm5, %ymm1, %ymm7
        vpand   %ymm8, %ymm6, %ymm6             /* half or 0   */
        vpand   %ymm8, %ymm7, %ymm7
        vpaddq  %ymm6, %ymm2, %ymm2
        vpaddq  %ymm7, %ymm3, %ymm3
        cmp     $1, %r11
        jg      .Lv8_step

.Lv8_fin:
        vpcmpeqd %ymm12, %ymm12, %ymm12
        vpcmpeqd %ymm13, %ymm13, %ymm13
        vpxor   %xmm4, %xmm4, %xmm4
        vpxor   %xmm5, %xmm5, %xmm5
        vpgatherqq %ymm12, (%rsi,%ymm2,8), %ymm4
        vpgatherqq %ymm13, (%rsi,%ymm3,8), %ymm5
        vpcmpgtq %ymm4, %ymm0, %ymm6
        vpcmpgtq %ymm5, %ymm1, %ymm7
        vpsubq  %ymm6, %ymm2, %ymm2             /* -(-1) == +1 */
        vpsubq  %ymm7, %ymm3, %ymm3
        vmovdqu %ymm2, (%r8)
        vmovdqu %ymm3, 32(%r8)

        add     $64, %rcx
        add     $64, %r8
        sub     $8, %r9
        cmp     $8, %r9
        jge     .Lv8_loop

/* ---------------- scalar tail (< 8 queries) ---------------- */
.Lscalar:
        test    %r9, %r9
        jle     .Ldone
.Ls_loop:
        mov     (%rcx), %rbx                    /* key          */
        xor     %r10d, %r10d                    /* base = 0     */
        mov     %rdi, %r11                      /* len  = n     */
        cmp     $1, %r11
        jle     .Ls_fin
.Ls_step:
        mov     %r11, %rdx
        shr     $1, %rdx                        /* half         */
        sub     %rdx, %r11                      /* len -= half  */
        lea     (%r10,%rdx), %rdx               /* cand = base+half */
        mov     -8(%rsi,%rdx,8), %rax           /* sorted[cand-1]   */
        cmp     %rbx, %rax
        cmovl   %rdx, %r10                      /* val < key -> advance */
        cmp     $1, %r11
        jg      .Ls_step
.Ls_fin:
        mov     (%rsi,%r10,8), %rax
        xor     %edx, %edx
        cmp     %rbx, %rax
        setl    %dl
        add     %rdx, %r10
        mov     %r10, (%r8)
        add     $8, %rcx
        add     $8, %r8
        dec     %r9
        jnz     .Ls_loop

.Ldone:
        vzeroupper
        pop     %rbx
        ret
        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
