.intel_syntax noprefix

.globl sort8
.text

// void sort8(long n, long *a)
// rdi = n, rsi = a
// The function sorts the array 'a' in groups of 8 elements.

sort8:
    push    r12                 // Save callee-saved registers
    push    r13
    push    r14
    push    r15
    push    rbp                 // rbp used as a scratch register
    push    rbx                 // rbx used as a scratch register

    mov     rcx, rdi            // n
    mov     r8, rsi             // a
    xor     r9, r9              // offset = 0

    vzeroupper                  // Zap upper state of YMM registers to avoid VEX/WEX transition penalties

    // We unroll the loop to process 2 groups of 8 elements (128 bytes) per iteration
    test    rcx, rcx
    jle     .Ldone

.Lloop:
    // Process first group of 8 elements (offset in r9)

    // 1. Load elements
    vmovq   xmm0, [r8 + r9]         // a[0], a[1]
    vmovq   xmm1, [r8 + r9 + 16]    // a[2], a[3]
    vmovq   xmm2, [r8 + r9 + 32]    // a[4], a[5]
    vmovq   xmm3, [r8 + r9 + 48]    // a[6], a[7]

    // 2. Shuffle to isolate lower 32-bit halves (q0, q2, q4, q6) and upper halves (q1, q3, q5, q7)
    // Result: xmm0=q0|q2, xmm1=q4|q6, xmm2=q1|q3, xmm3=q5|q7
    vpshufd xmm0, xmm0, 0x08        // a0, a2
    vpshufd xmm1, xmm1, 0x08        // a4, a6
    vpshufd xmm2, xmm2, 0x0D        // a1, a3
    vpshufd xmm3, xmm3, 0x0D        // a5, a7

    // 3. Interleave to form QN1 (evens) and QN2 (odds)
    vpunpcklqdq xmm4, xmm0, xmm1    // QN1: a0, a2, a4, a6
    vpunpcklqdq xmm5, xmm2, xmm3    // QN2: a1, a3, a5, a7

    // 4. Sort 4-element vectors
    vpminsd xmm0, xmm4, xmm5        // Q1: mins
    vpmaxsd xmm1, xmm4, xmm5        // Q2: maxs

    vpshufd xmm2, xmm0, 0x4E        // Swap 64-bit halves of Q1
    vpminsd xmm3, xmm0, xmm2        // Q3: mins of left/right halves of Q1
    vpmaxsd xmm0, xmm0, xmm2        // Q4: maxs of left/right halves of Q1

    vpshufd xmm2, xmm1, 0x4E        // Swap 64-bit halves of Q2
    vpminsd xmm4, xmm1, xmm2        // Q5: mins of left/right halves of Q2
    vpmaxsd xmm1, xmm1, xmm2        // Q6: maxs of left/right halves of Q2

    vpshufd xmm2, xmm3, 0xB1        // Swap 32-bit elements within halves of Q3
    vpminsd xmm3, xmm3, xmm2        // Min of pairs
    vpmaxsd xmm2, xmm2, xmm3        // Max of pairs (restoring xmm2)
    vmovd   xmm3, xmm3

    vpshufd xmm5, xmm0, 0xB1        // Swap 32-bit elements within halves of Q4
    vpminsd xmm0, xmm0, xmm5        // Min of pairs
    vpmaxsd xmm5, xmm5, xmm0        // Max of pairs (restoring xmm5)

    vpshufd xmm6, xmm4, 0xB1        // Swap 32-bit elements within halves of Q5
    vpminsd xmm4, xmm4, xmm6        // Min of pairs
    vpmaxsd xmm6, xmm6, xmm4        // Max of pairs (restoring xmm6)

    vpshufd xmm7, xmm1, 0xB1        // Swap 32-bit elements within halves of Q6
    vpminsd xmm1, xmm1, xmm7        // Min of pairs
    vpmaxsd xmm7, xmm7, xmm1        // Max of pairs (restoring xmm7)

    // 5. Reconstruct arrays per 2 sorted groups of 4
    movd    r10d, xmm3          // Q7[0]
    movd    r11d, xmm2          // Q8[0]
    movd    r12d, xmm0          // Q7[1]
    movd    r13d, xmm5          // Q8[1]
    movd    r14d, xmm4          // Q7[2]
    movd    r15d, xmm6          // Q8[2]
    movd    ebp,  xmm1          // Q7[3]
    movd    ebx,  xmm7          // Q8[3]

    // Sort 4 with 2x2 compare-exchange
    cmp     r10d, r12d
    jle     .L1
    xchg    r10d, r12d
.L1:
    cmp     r11d, r13d
    jle     .L2
    xchg    r11d, r13d
.L2:
    cmp     r14d, ebp
    jle     .L3
    xchg    r14d, ebp
.L3:
    cmp     r15d, ebx
    jle     .L4
    xchg    r15d, ebx
.L4:

    // Sort 2x2 from middle
    cmp     r12d, r14d
    jle     .L5
    xchg    r12d, r14d
.L5:
    cmp     r13d, r15d
    jle     .L6
    xchg    r13d, r15d
.L6:

    // Final corrections
    cmp     r10d, r12d
    jle     .L7
    xchg    r10d, r12d
.L7:
    cmp     r11d, r13d
    jle     .L8
    xchg    r11d, r13d
.L8:
    cmp     r14d, ebp
    jle     .L9
    xchg    r14d, ebp
.L9:
    cmp     r15d, ebx
    jle     .L10
    xchg    r15d, ebx
.L10:

    // Store Group 1 (even indices 0, 2, 4, 6)
    movd    [r8 + r9],      r10d    // a[0]
    movd    [r8 + r9 + 16], r12d    // a[2]
    movd    [r8 + r9 + 32], r14d    // a[4]
    movd    [r8 + r9 + 48], ebp     // a[6]

    // Sort 4 with 2x2 compare-exchange (for Group 2)
    cmp     r11d, r13d
    jle     .L11
    xchg    r11d, r13d
.L11:
    cmp     r15d, ebx
    jle     .L12
    xchg    r15d, ebx
.L12:

    // Sort 2x2 from middle
    cmp     r13d, r15d
    jle     .L13
    xchg    r13d, r15d
.L13:

    // Final corrections
    cmp     r11d, r13d
    jle     .L14
    xchg    r11d, r13d
.L14:
    cmp     r15d, ebx
    jle     .L15
    xchg    r15d, ebx
.L15:

    // Store Group 2 (odd indices 1, 3, 5, 7)
    movd    [r8 + r9 + 8],  r11d    // a[1]
    movd    [r8 + r9 + 24], r13d    // a[3]
    movd    [r8 + r9 + 40], r15d    // a[5]
    movd    [r8 + r9 + 56], ebx     // a[7]


    // Second Group (Offsets +64)
    // 1. Load elements
    vmovq   xmm0, [r8 + r9 + 64]        // a[8], a[9]
    vmovq   xmm1, [r8 + r9 + 64 + 16]   // a[10], a[11]
    vmovq   xmm2, [r8 + r9 + 64 + 32]   // a[12], a[13]
    vmovq   xmm3, [r8 + r9 + 64 + 48]   // a[14], a[15]

    // 2. Shuffle to isolate lower 32-bit halves
    vpshufd xmm0, xmm0, 0x08
    vpshufd xmm1, xmm1, 0x08
    vpshufd xmm2, xmm2, 0x0D
    vpshufd xmm3, xmm3, 0x0D

    // 3. Interleave to form QN1 (evens) and QN2 (odds)
    vpunpcklqdq xmm4, xmm0, xmm1    // QN1
    vpunpcklqdq xmm5, xmm2, xmm3    // QN2

    // 4. Sort 4-element vectors
    vpminsd xmm0, xmm4, xmm5        // Q1
    vpmaxsd xmm1, xmm4, xmm5        // Q2

    vpshufd xmm2, xmm0, 0x4E
    vpminsd xmm3, xmm0, xmm2        // Q3
    vpmaxsd xmm0, xmm0, xmm2        // Q4

    vpshufd xmm2, xmm1, 0x4E
    vpminsd xmm4, xmm1, xmm2        // Q5
    vpmaxsd xmm1, xmm1, xmm2        // Q6

    vpshufd xmm2, xmm3, 0xB1
    vpminsd xmm3, xmm3, xmm2
    vpmaxsd xmm2, xmm2, xmm3
    vmovd   xmm3, xmm3

    vpshufd xmm5, xmm0, 0xB1
    vpminsd xmm0, xmm0, xmm5
    vpmaxsd xmm5, xmm5, xmm0

    vpshufd xmm6, xmm4, 0xB1
    vpminsd xmm4, xmm4, xmm6
    vpmaxsd xmm6, xmm6, xmm4

    vpshufd xmm7, xmm1, 0xB1
    vpminsd xmm1, xmm1, xmm7
    vpmaxsd xmm7, xmm7, xmm1

    // 5. Reconstruct arrays per 2 sorted groups of 4
    movd    r10d, xmm3
    movd    r11d, xmm2
    movd    r12d, xmm0
    movd    r13d, xmm5
    movd    r14d, xmm4
    movd    r15d, xmm6
    movd    ebp,  xmm1
    movd    ebx,  xmm7

    // Sort 4 with 2x2 compare-exchange
    cmp     r10d, r12d
    jle     .L21
    xchg    r10d, r12d
.L21:
    cmp     r11d, r13d
    jle     .L22
    xchg    r11d, r13d
.L22:
    cmp     r14d, ebp
    jle     .L23
    xchg    r14d, ebp
.L23:
    cmp     r15d, ebx
    jle     .L24
    xchg    r15d, ebx
.L24:

    // Sort 2x2 from middle
    cmp     r12d, r14d
    jle     .L25
    xchg    r12d, r14d
.L25:
    cmp     r13d, r15d
    jle     .L26
    xchg    r13d, r15d
.L26:

    // Final corrections
    cmp     r10d, r12d
    jle     .L27
    xchg    r10d, r12d
.L27:
    cmp     r11d, r13d
    jle     .L28
    xchg    r11d, r13d
.L28:
    cmp     r14d, ebp
    jle     .L29
    xchg    r14d, ebp
.L29:
    cmp     r15d, ebx
    jle     .L30
    xchg    r15d, ebx
.L30:

    // Store Group 1 (evens)
    movd    [r8 + r9 + 64],      r10d
    movd    [r8 + r9 + 64 + 16], r12d
    movd    [r8 + r9 + 64 + 32], r14d
    movd    [r8 + r9 + 64 + 48], ebp

    // Sort 4 with 2x2 compare-exchange (Group 2)
    cmp     r11d, r13d
    jle     .L31
    xchg    r11d, r13d
.L31:
    cmp     r15d, ebx
    jle     .L32
    xchg    r15d, ebx
.L32:

    // Sort 2x2 from middle
    cmp     r13d, r15d
    jle     .L33
    xchg    r13d, r15d
.L33:

    // Final corrections
    cmp     r11d, r13d
    jle     .L34
    xchg    r11d, r13d
.L34:
    cmp     r15d, ebx
    jle     .L35
    xchg    r15d, ebx
.L35:

    // Store Group 2 (odds)
    movd    [r8 + r9 + 64 + 8],  r11d
    movd    [r8 + r9 + 64 + 24], r13d
    movd    [r8 + r9 + 64 + 40], r15d
    movd    [r8 + r9 + 64 + 56], ebx

    add     r9, 128
    sub     rcx, 2              // rcx = n - offset
    cmp     rcx, 0
    jg      .Lloop

.Ldone:
    pop     rbx
    pop     rbp
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    ret

.section .note.GNU-stack,"",@progbits
