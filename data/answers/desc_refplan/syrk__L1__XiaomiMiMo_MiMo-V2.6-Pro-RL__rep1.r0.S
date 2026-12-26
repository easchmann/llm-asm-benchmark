        .text
        .globl  syrk
        .type   syrk, @function
syrk:
        push    rbx

        mov     rbx, rsi
        and     rbx, -4                 /* rbx = m & -4 : number of vector elements */

        mov     r9, rdx                 /* r9  -> row i of C */
        mov     r8, rcx                 /* r8  -> row i of A */
        xor     edx, edx                /* rdx  = i */

.Lrow:
        mov     r10, rcx                /* r10 -> row j of A */
        xor     r11d, r11d              /* r11  = j */

.Lcol:
        /* ---- d = sum_k A[i][k] * A[j][k] ---- */
        vxorpd  ymm2, ymm2, ymm2
        xor     eax, eax                /* k = 0 */
        test    rbx, rbx
        jz      .Lvecdone

.Lvec:
        vmovupd ymm3, [r8 + rax*8]
        vmulpd  ymm3, ymm3, [r10 + rax*8]
        vaddpd  ymm2, ymm2, ymm3
        add     rax, 4
        cmp     rax, rbx
        jl      .Lvec

.Lvecdone:
        /* horizontal reduction of ymm2 -> xmm2[0] */
        vextractf128 xmm3, ymm2, 1
        vaddpd  xmm2, xmm2, xmm3
        vunpckhpd xmm3, xmm2, xmm2
        vaddpd  xmm2, xmm2, xmm3

        /* scalar tail: rbx <= k < m */
        cmp     rax, rsi
        jge     .Ltaildone

.Ltail:
        vmovsd  xmm3, [r8 + rax*8]
        vmulsd  xmm3, xmm3, [r10 + rax*8]
        vaddsd  xmm2, xmm2, xmm3
        inc     rax
        cmp     rax, rsi
        jl      .Ltail

.Ltaildone:
        /* C[i][j] = beta * C[i][j] + alpha * d */
        lea     rax, [r9 + r11*8]       /* &C[i][j] */
        vmulsd  xmm2, xmm2, xmm0       /* alpha * d */
        vmovsd  xmm3, [rax]
        vmulsd  xmm3, xmm3, xmm1       /* beta * C[i][j] */
        vaddsd  xmm2, xmm2, xmm3
        vmovsd  [rax], xmm2

        /* next j */
        lea     r10, [r10 + rsi*8]      /* -> row j+1 of A */
        inc     r11
        cmp     r11, rdx
        jle     .Lcol                   /* keep going while j <= i */

        /* next i */
        lea     r9, [r9 + rdi*8]        /* -> row i+1 of C */
        lea     r8, [r8 + rsi*8]        /* -> row i+1 of A */
        inc     rdx
        cmp     rdx, rdi
        jl      .Lrow

        vzeroupper
        pop     rbx
        ret
        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
