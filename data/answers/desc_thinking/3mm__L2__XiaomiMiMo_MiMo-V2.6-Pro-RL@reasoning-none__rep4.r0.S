/*
 * mm3
 *
 * Computes G = (A B)(C D) where A is ni x nk, B is nk x nj, C is nj x nm,
 * and D is nm x nl. E and F serve as scratch space for the intermediate
 * results A*B (ni x nj) and C*D (nj x nl).
 *
 * Implementation:
 * 1. Compute F = C * D (nj x nl) using an AVX/AVX2 blocked kernel with
 *    horizontal accumulation.
 * 2. Compute E = A * B (ni x nj) using the same blocked kernel.
 * 3. Compute G = E * F blocked to optimise cache reuse of F.
 *
 * System V AMD64 Calling Convention:
 * ni %rdi, nj %rsi, nk %rdx, nl %rcx, nm %r8
 * E %r9, A 8(%rsp), B 16(%rsp), F 24(%rsp), C 32(%rsp), D 40(%rsp), G 48(%rsp)
 */

        .text
        .intel_syntax noprefix
        .globl  mm3
        .type   mm3, @function
mm3:
        // ---------------------------------------------------------------
        // Prologue
        // ---------------------------------------------------------------
        push    rbp
        mov     rbp, rsp
        push    rbx
        push    r12
        push    r13
        push    r14
        push    r15
        // Note: 5 pushes = 40 bytes, plus 8 for rbp = 48. rsp is 16-byte aligned.

        // ---------------------------------------------------------------
        // Arguments into caller-saved registers + stack
        // ---------------------------------------------------------------
        mov     [rbp-0x40], rdi                 // ni
        mov     [rbp-0x48], rsi                 // nj
        mov     [rbp-0x50], rdx                 // nk
        mov     [rbp-0x58], rcx                 // nl
        mov     [rbp-0x60], r8                  // nm
        mov     [rbp-0x68], r9                  // E

        // ---------------------------------------------------------------
        // Register Map (non-volatile call-preserved)
        //   rbx   : scratch / address arithmetic
        //   r12   : scratch
        //   r13   : 2 * nl (row step F)
        //   r14   : scratch
        //   r15   : scratch
        //   xmm8 - xmm15 : multipliers / sums
        // ---------------------------------------------------------------

        // ---------------------------------------------------------------
        // PHASE 1: F = C * D (nj x nl)
        // ---------------------------------------------------------------
        mov     rsi, [rbp-0x48]                 // rsi = nj
        mov     rdi, [rbp-0x58]                 // rdi = nl
        lea     r13, [rdi*2]                    // r13 = 2 * nl

        mov     rax, [rbp+0x28]                 // C
        mov     rdx, [rbp+0x30]                 // D
        mov     r12, [rbp+0x20]                 // F

        xor     rbp, rbp                        // i = 0

1:      // loop over rows of C (i)
        cmp     rbp, rsi
        jge     100f

        lea     r14, [rax + rbp*8]              // r14 = &C[i][0]
        xor     r10, r10                        // j = 0

2:      // loop over rows of D (j)
        cmp     r10, rdi
        jge     110f

        lea     r15, [rdx + r10*8]              // r15 = &D[j][0]

        vxorpd  ymm4, ymm4, ymm4
        vxorpd  ymm5, ymm5, ymm5
        vxorpd  ymm6, ymm6, ymm6
        vxorpd  ymm7, ymm7, ymm7

        mov     r11, [rbp-0x60]                 // r11 = nm
        xor     r8, r8

3:      // loop over k (dot product)
        mov     rbx, r11
        sub     rbx, r8
        cmp     rbx, 4
        jl      20f

        vmovupd ymm0, [r14 + r8*8]
        vmovupd ymm2, [r15 + r8*8]
        vmulpd  ymm3, ymm0, ymm2
        vaddpd  ymm4, ymm4, ymm3

        add     r8, 4
        cmp     r8, r11
        jl      3b

10:     // Sum ymm4
        vextractf128      xmm0, ymm4, 1
        vaddpd            xmm4, xmm4, xmm0
        vunpckhpd         xmm0, xmm4, xmm4
        vaddsd            xmm4, xmm4, xmm0
        vaddsd            xmm5, xmm5, xmm4
        jmp     15f

20:     // scalar fallback for remainder or small nm
        vzeroupper
        cmp     r8, r11
        jge     30f

25:     vmovsd            xmm0, [r14 + r8*8]
        vmovsd            xmm1, [r15 + r8*8]
        vmulsd            xmm0, xmm0, xmm1
        vaddsd            xmm5, xmm5, xmm0
        inc     r8
        cmp     r8, r11
        jl      25b

30:     // Transfer g_sum from xmm5 if we used scalar
        vaddsd            xmm7, xmm7, xmm5

15:     // Store result
        vextractf128      xmm0, ymm7, 1
        vaddpd            xmm7, xmm7, xmm0
        vunpckhpd         xmm0, xmm7, xmm7
        vaddsd            xmm7, xmm7, xmm0

        lea     rbx, [r12 + rbp*8]
        vmovsd            [rbx + r10*8], xmm7

        inc     r10
        jmp     2b

110:    inc     rbp
        jmp     1b

100:    vzeroupper

        // ---------------------------------------------------------------
        // PHASE 2: E = A * B (ni x nk)
        // ---------------------------------------------------------------
        mov     rsi, [rbp-0x40]                 // rsi = ni
        mov     rdi, [rbp-0x48]                 // rdi = nj
        lea     r13, [rdi*2]                    // r13 = 2 * nj

        mov     rax, [rbp+0x08]                 // A
        mov     rdx, [rbp+0x10]                 // B
        mov     r12, [rbp-0x68]                 // E

        xor     rbp, rbp

1000:   cmp     rbp, rsi
        jge     2000f

        lea     r14, [rax + rbp*8]
        xor     r10, r10

2010:   cmp     r10, rdi
        jge     2100f

        lea     r15, [rdx + r10*8]

        vxorpd  ymm4, ymm4, ymm4
        vxorpd  ymm5, ymm5, ymm5
        vxorpd  ymm6, ymm6, ymm6
        vxorpd  ymm7, ymm7, ymm7

        mov     r11, [rbp-0x50]                 // r11 = nk
        xor     r8, r8

2030:   mov     rbx, r11
        sub     rbx, r8
        cmp     rbx, 4
        jl      2020f

        vmovupd ymm0, [r14 + r8*8]
        vmovupd ymm2, [r15 + r8*8]
        vmulpd  ymm3, ymm0, ymm2
        vaddpd  ymm4, ymm4, ymm3

        add     r8, 4
        cmp     r8, r11
        jl      2030b

2015:   vextractf128      xmm0, ymm4, 1
        vaddpd            xmm4, xmm4, xmm0
        vunpckhpd         xmm0, xmm4, xmm4
        vaddsd            xmm4, xmm4, xmm0
        vaddsd            xmm5, xmm5, xmm4
        jmp     2040f

2020:   vzeroupper
        cmp     r8, r11
        jge     2060f

2050:   vmovsd            xmm0, [r14 + r8*8]
        vmovsd            xmm1, [r15 + r8*8]
        vmulsd            xmm0, xmm0, xmm1
        vaddsd            xmm5, xmm5, xmm0
        inc     r8
        cmp     r8, r11
        jl      2050b

2060:   vaddsd            xmm7, xmm7, xmm5

2040:   vextractf128      xmm0, ymm7, 1
        vaddpd            xmm7, xmm7, xmm0
        vunpckhpd         xmm0, xmm7, xmm7
        vaddsd            xmm7, xmm7, xmm0

        lea     rbx, [r12 + rbp*8]
        vmovsd            [rbx + r10*8], xmm7

        inc     r10
        jmp     2010b

2100:   inc     rbp
        jmp     1000b

2000:   vzeroupper

        // ---------------------------------------------------------------
        // PHASE 3: G = E * F (ni x nl)
        // ---------------------------------------------------------------
        mov     r13, [rbp-0x58]                 // r13 = nl
        mov     rsi, [rbp-0x40]                 // rsi = ni
        mov     rdi, [rbp-0x48]                 // rdi = nj

        mov     rax, [rbp-0x68]                 // E
        mov     r12, [rbp+0x20]                 // F
        mov     rdx, [rbp+0x38]                 // G

        xor     rbp, rbp

3000:   cmp     rbp, rsi
        jge     4000f

        lea     r14, [rax + rbp*8]              // r14 = &E[i][0]
        xor     r10, r10

3010:   cmp     r10, r13
        jge     3100f

        lea     r15, [r12 + r10*8]              // r15 = &F[0][j]

        vxorpd  ymm4, ymm4, ymm4
        vxorpd  ymm5, ymm5, ymm5
        vxorpd  ymm6, ymm6, ymm6
        vxorpd  ymm7, ymm7, ymm7

        mov     r11, rdi                        // r11 = nj
        xor     r8, r8

3030:   mov     rbx, r11
        sub     rbx, r8
        cmp     rbx, 4
        jl      3020f

        vmovupd ymm0, [r14 + r8*8]
        vmovupd ymm2, [r15 + r8*8]
        vmulpd  ymm3, ymm0, ymm2
        vaddpd  ymm4, ymm4, ymm3

        add     r8, 4
        cmp     r8, r11
        jl      3030b

3015:   vextractf128      xmm0, ymm4, 1
        vaddpd            xmm4, xmm4, xmm0
        vunpckhpd         xmm0, xmm4, xmm4
        vaddsd            xmm4, xmm4, xmm0
        vaddsd            xmm5, xmm5, xmm4
        jmp     3040f

3020:   vzeroupper
        cmp     r8, r11
        jge     3060f

3050:   vmovsd            xmm0, [r14 + r8*8]
        vmovsd            xmm1, [r15 + r8*8]
        vmulsd            xmm0, xmm0, xmm1
        vaddsd            xmm5, xmm5, xmm0
        inc     r8
        cmp     r8, r11
        jl      3050b

3060:   vaddsd            xmm7, xmm7, xmm5

3040:   vextractf128      xmm0, ymm7, 1
        vaddpd            xmm7, xmm7, xmm0
        vunpckhpd         xmm0, xmm7, xmm7
        vaddsd            xmm7, xmm7, xmm0

        lea     rbx, [rdx + rbp*8]
        vmovsd            [rbx + r10*8], xmm7

        inc     r10
        jmp     3010b

3100:   inc     rbp
        jmp     3000b

4000:   vzeroupper

        // ---------------------------------------------------------------
        // Epilogue
        // ---------------------------------------------------------------
        pop     r15
        pop     r14
        pop     r13
        pop     r12
        pop     rbx
        pop     rbp
        ret

        .size   mm3, .-mm3
