    .text
    .globl sort8
    .type sort8, @function

// void sort8(long n, long *a)
// Sort each consecutive group of 8 elements in ascending order
sort8:
    // Save callee-saved registers we'll use
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    // rdi = n, rsi = a
    // Calculate number of blocks (n/8)
    mov     %rdi, %rax
    shr     $3, %rax                // rax = number of blocks

    // Use rcx as loop counter
    mov     %rax, %rcx

    // Use rdx as block offset (in elements)
    xor     %edx, %edx

.Lblock_loop:
    test    %rcx, %rcx
    jz      .Ldone

    // Load 8 elements into ymm0 (using AVX2)
    // We'll use ymm0 to hold the 8 longs
    vmovdqu (%rsi, %rdx, 8), %ymm0
    
    // Split into two 128-bit halves: ymm0 = [7,6,5,4,3,2,1,0]
    // Use xmm1 = upper half (elements 4-7), xmm0 = lower half (elements 0-3)
    vperm2i128 $0x31, %ymm0, %ymm0, %ymm1  // ymm1 = [7,6,5,4,  , , , ] (elements 4-7)
    vperm2i128 $0x00, %ymm0, %ymm0, %ymm0  // keep lower half in ymm0 (elements 0-3)

    // Now we have:
    // xmm0 = [3,2,1,0] (lower 4 elements)
    // xmm1 = [7,6,5,4] (upper 4 elements)

    // Sort each group of 4 using sorting network (signed 64-bit)
    // We'll use SSE2 cmpltpd-style compares on 64-bit integers via pcmpgtq
    
    // Sort xmm0 (elements 0-3)
    // Sorting network for 4 elements (a,b,c,d):
    // Step 1: compare (0,1), (2,3)
    movdqa  %xmm0, %xmm2           // xmm2 = original
    pshufd  $0x4e, %xmm0, %xmm3    // xmm3 = swapped halves [3,2,1,0] -> [1,0,3,2]
    // Actually easier to use scalar approach with SSE2 min/max on val8qi
    // But since we're using AVX2, we can use vpminsq/vpmaxsq (AVX2)
    
    // For 64-bit integers, use vpminsq/vpmaxsq (AVX2)
    // Sort xmm0 (4 elements) using sorting network
    // We'll do it by extracting to GPRs, but let's do SIMD properly
        
    // Alternative: use scalar extraction with movq/pextrq for simplicity
    // Extract the 4 elements of xmm0
    movq    %xmm0, %r8              // r8 = element 0
    pextrq  $1, %xmm0, %r9          // r9 = element 1
    pextrq  $2, %xmm0, %r10         // r10 = element 2
    pextrq  $3, %xmm0, %r11         // r11 = element 3

    // Sort these 4 with scalar comparison
    // (0,1)
    cmp     %r9, %r8
    jle     1f
    xchg    %r8, %r9
1:
    // (2,3)
    cmp     %r11, %r10
    jle     2f
    xchg    %r10, %r11
2:
    // (0,2)
    cmp     %r10, %r8
    jle     3f
    xchg    %r8, %r10
3:
    // (1,3)
    cmp     %r11, %r9
    jle     4f
    xchg    %r9, %r11
4:
    // (1,2)
    cmp     %r10, %r9
    jle     5f
    xchg    %r9, %r10
5:
    // Now sorted: r8,r9,r10,r11
    // Put back into xmm0
    movq    %r8, %xmm0
    pinsrq  $1, %r9, %xmm0
    pinsrq  $2, %r10, %xmm0
    pinsrq  $3, %r11, %xmm0

    // Similarly sort xmm1 (elements 4-7)
    movq    %xmm1, %r12
    pextrq  $1, %xmm1, %r13
    pextrq  $2, %xmm1, %r14
    pextrq  $3, %xmm1, %r15

    // (0,1)
    cmp     %r13, %r12
    jle     6f
    xchg    %r12, %r13
6:
    // (2,3)
    cmp     %r15, %r14
    jle     7f
    xchg    %r14, %r15
7:
    // (0,2)
    cmp     %r14, %r12
    jle     8f
    xchg    %r12, %r14
8:
    // (1,3)
    cmp     %r15, %r13
    jle     9f
    xchg    %r13, %r15
9:
    // (1,2)
    cmp     %r14, %r13
    jle     10f
    xchg    %r13, %r14
10:
    // Now sorted: r12,r13,r14,r15
    movq    %r12, %xmm1
    pinsrq  $1, %r13, %xmm1
    pinsrq  $2, %r14, %xmm1
    pinsrq  $3, %r15, %xmm1

    // Now merge the two sorted halves into a single sorted 8-element list
    // We have sorted xmm0 = [0,1,2,3] and xmm1 = [4,5,6,7]
    // We need to do a merge of two sorted 4-element lists to get 8 sorted
    
    // Extract both halves into registers
    movq    %xmm0, %r8
    pextrq  $1, %xmm0, %r9
    pextrq  $2, %xmm0, %r10
    pextrq  $3, %xmm0, %r11
    movq    %xmm1, %r12
    pextrq  $1, %xmm1, %r13
    pextrq  $2, %xmm1, %r14
    pextrq  $3, %xmm1, %r15

    // Merge: r8,r9,r10,r11 and r12,r13,r14,r15
    // Use a simple merge sort approach
    // Result should go to r8-r15 in sorted order
    
    // We'll use a temporary array on stack, but that's fine
    // Actually let's just do a sorting network for 8 elements
    // Since we already have the values, this is easiest

    // Full sorting network for 8 elements (r8-r15)
    // Using the known optimal 19-comparator network

    // Stage 1: (0,1), (2,3), (4,5), (6,7)
    cmp     %r9, %r8
    jle     11f
    xchg    %r8, %r9
11:
    cmp     %r11, %r10
    jle     12f
    xchg    %r10, %r11
12:
    cmp     %r13, %r12
    jle     13f
    xchg    %r12, %r13
13:
    cmp     %r15, %r14
    jle     14f
    xchg    %r14, %r15
14:

    // Stage 2: (0,2), (1,3), (4,6), (5,7)
    cmp     %r10, %r8
    jle     15f
    xchg    %r8, %r10
15:
    cmp     %r11, %r9
    jle     16f
    xchg    %r9, %r11
16:
    cmp     %r14, %r12
    jle     17f
    xchg    %r12, %r14
17:
    cmp     %r15, %r13
    jle     18f
    xchg    %r13, %r15
18:

    // Stage 3: (1,2), (5,6), (0,4), (3,7)
    cmp     %r10, %r9
    jle     19f
    xchg    %r9, %r10
19:
    cmp     %r14, %r13
    jle     20f
    xchg    %r13, %r14
20:
    cmp     %r12, %r8
    jle     21f
    xchg    %r8, %r12
21:
    cmp     %r15, %r11
    jle     22f
    xchg    %r11, %r15
22:

    // Stage 4: (1,4), (2,5), (3,6)
    cmp     %r12, %r9
    jle     23f
    xchg    %r9, %r12
23:
    cmp     %r13, %r10
    jle     24f
    xchg    %r10, %r13
24:
    cmp     %r14, %r11
    jle     25f
    xchg    %r11, %r14
25:

    // Stage 5: (2,4), (3,5)
    cmp     %r12, %r10
    jle     26f
    xchg    %r10, %r12
26:
    cmp     %r13, %r11
    jle     27f
    xchg    %r11, %r13
27:

    // Stage 6: (3,4)
    cmp     %r12, %r11
    jle     28f
    xchg    %r11, %r12
28:

    // Store back to memory
    movq    %r8,  0(%rsi, %rdx, 8)
    movq    %r9,  8(%rsi, %rdx, 8)
    movq    %r10, 16(%rsi, %rdx, 8)
    movq    %r11, 24(%rsi, %rdx, 8)
    movq    %r12, 32(%rsi, %rdx, 8)
    movq    %r13, 40(%rsi, %rdx, 8)
    movq    %r14, 48(%rsi, %rdx, 8)
    movq    %r15, 56(%rsi, %rdx, 8)

    // Next block
    inc     %rdx
    dec     %rcx
    jmp     .Lblock_loop

.Ldone:
    // Restore callee-saved registers
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   sort8, .-sort8
