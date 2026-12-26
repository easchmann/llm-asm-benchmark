/* sort8.S - Sort each group of 8 longs in the array */
.text
.globl sort8
.type sort8, @function

sort8:
    /* Save callee-saved registers */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    
    /* rdi = n, rsi = a */
    movq    %rdi, %r13          /* n */
    movq    %rsi, %r14          /* a */
    
    /* Number of blocks = n/8 */
    movq    %r13, %rax
    shrq    $3, %rax            /* rax = n/8 */
    movq    %rax, %r12          /* r12 = number of blocks */
    
    /* Initialize block index */
    xorl    %ebx, %ebx          /* rbx = block index */
    
.Lloop_blocks:
    cmpq    %r12, %rbx
    jge     .Ldone
    
    /* Load 8 longs from a[block] into ymm0 */
    movq    %r14, %rdx
    imulq   $64, %rbx, %rcx     /* offset = block * 64 bytes */
    addq    %rcx, %rdx
    vmovdqu (%rdx), %ymm0       /* ymm0 = [a0, a1, a2, a3, a4, a5, a6, a7] */
    
    /* Sorting network for 8 elements using AVX2 */
    
    /* Step 1: Sort pairs (0,1), (2,3), (4,5), (6,7) */
    /* Extract even indices: [0,2,4,6] and odd indices: [1,3,5,7] */
    vmovdqa %ymm0, %ymm1
    vpermq  $0xD8, %ymm0, %ymm1  /* [0,2,4,6, 0,2,4,6] pattern */
    vpermq  $0x8D, %ymm0, %ymm2  /* [1,3,5,7, 1,3,5,7] pattern */
    /* Actually, simpler approach: use unpack */
    
    /* Let's do pairwise min/max using vperm2i128 and lane shuffles */
    vmovdqa %ymm0, %ymm3
    vpxor   %ymm4, %ymm4, %ymm4
    
    /* For pairs (0,1), (2,3), (4,5), (6,7):
       We want to compare and swap adjacent 64-bit elements */
    
    /* Create mask for comparison - odd vs even */
    vpermq  $0x4E, %ymm0, %ymm1  /* ymm1 = [4,5,6,7,0,1,2,3] - shifted by 4 */
    
    /* Alternative: use vpblendd to extract */
    /* Extract even positions into ymm2 using vpermpd-like approach */
    
    /* Use a known working method: */
    /* Shuffle so that we have [a0,a1,a2,a3] in low lane and [a4,a5,a6,a7] in high lane */
    vmovdqa %ymm0, %ymm1
    vpshufd $0x44, %ymm0, %ymm2   /* [a0,a1,a2,a3, a0,a1,a2,a3] - not quite */
    
    /* Let me use a simpler approach with scalar extraction for this critical part */
    /* Since we have 8 elements, use vpextrq and scalar operations */
    
    /* Extract all 8 elements to registers */
    vpextrq $0, %xmm0, %rax
    vpextrq $1, %xmm0, %rbx
    vpextrq $2, %xmm0, %rcx
    vpextrq $3, %xmm0, %r8
    vextracti128 $1, %ymm0, %xmm1
    vpextrq $0, %xmm1, %r9
    vpextrq $1, %xmm1, %r10
    vpextrq $2, %xmm1, %r11
    vpextrq $3, %xmm1, %r12
    
    /* Now we have rax, rbx, rcx, r8, r9, r10, r11, r12 as our 8 elements */
    /* Bubble sort these 8 registers */
    
    /* Sort 8 elements: simple bubble sort */
    
    /* Pass 1: compare adjacent pairs */
    cmpq    %rbx, %rax
    jle     1f
    xchgq   %rax, %rbx
1:
    cmpq    %rcx, %rbx
    jle     2f
    xchgq   %rbx, %rcx
2:
    cmpq    %r8, %rcx
    jle     3f
    xchgq   %rcx, %r8
3:
    cmpq    %r9, %r8
    jle     4f
    xchgq   %r8, %r9
4:
    cmpq    %r10, %r9
    jle     5f
    xchgq   %r9, %r10
5:
    cmpq    %r11, %r10
    jle     6f
    xchgq   %r10, %r11
6:
    cmpq    %r12, %r11
    jle     7f
    xchgq   %r11, %r12
7:
    
    /* Pass 2 */
    cmpq    %rbx, %rax
    jle     8f
    xchgq   %rax, %rbx
8:
    cmpq    %rcx, %rbx
    jle     9f
    xchgq   %rbx, %rcx
9:
    cmpq    %r8, %rcx
    jle     10f
    xchgq   %rcx, %r8
10:
    cmpq    %r9, %r8
    jle     11f
    xchgq   %r8, %r9
11:
    cmpq    %r10, %r9
    jle     12f
    xchgq   %r9, %r10
12:
    cmpq    %r11, %r10
    jle     13f
    xchgq   %r10, %r11
13:
    cmpq    %r12, %r11
    jle     14f
    xchgq   %r11, %r12
14:
    
    /* Pass 3 */
    cmpq    %rbx, %rax
    jle     15f
    xchgq   %rax, %rbx
15:
    cmpq    %rcx, %rbx
    jle     16f
    xchgq   %rbx, %rcx
16:
    cmpq    %r8, %rcx
    jle     17f
    xchgq   %rcx, %r8
17:
    cmpq    %r9, %r8
    jle     18f
    xchgq   %r8, %r9
18:
    cmpq    %r10, %r9
    jle     19f
    xchgq   %r9, %r10
19:
    cmpq    %r11, %r10
    jle     20f
    xchgq   %r10, %r11
20:
    cmpq    %r12, %r11
    jle     21f
    xchgq   %r11, %r12
21:
    
    /* Pass 4 */
    cmpq    %rbx, %rax
    jle     22f
    xchgq   %rax, %rbx
22:
    cmpq    %rcx, %rbx
    jle     23f
    xchgq   %rbx, %rcx
23:
    cmpq    %r8, %rcx
    jle     24f
    xchgq   %rcx, %r8
24:
    cmpq    %r9, %r8
    jle     25f
    xchgq   %r8, %r9
25:
    cmpq    %r10, %r9
    jle     26f
    xchgq   %r9, %r10
26:
    cmpq    %r11, %r10
    jle     27f
    xchgq   %r10, %r11
27:
    cmpq    %r12, %r11
    jle     28f
    xchgq   %r11, %r12
28:
    
    /* Pass 5 */
    cmpq    %rbx, %rax
    jle     29f
    xchgq   %rax, %rbx
29:
    cmpq    %rcx, %rbx
    jle     30f
    xchgq   %rbx, %rcx
30:
    cmpq    %r8, %rcx
    jle     31f
    xchgq   %rcx, %r8
31:
    cmpq    %r9, %r8
    jle     32f
    xchgq   %r8, %r9
32:
    cmpq    %r10, %r9
    jle     33f
    xchgq   %r9, %r10
33:
    cmpq    %r11, %r10
    jle     34f
    xchgq   %r10, %r11
34:
    cmpq    %r12, %r11
    jle     35f
    xchgq   %r11, %r12
35:
    
    /* Pass 6 */
    cmpq    %rbx, %rax
    jle     36f
    xchgq   %rax, %rbx
36:
    cmpq    %rcx, %rbx
    jle     37f
    xchgq   %rbx, %rcx
37:
    cmpq    %r8, %rcx
    jle     38f
    xchgq   %rcx, %r8
38:
    cmpq    %r9, %r8
    jle     39f
    xchgq   %r8, %r9
39:
    cmpq    %r10, %r9
    jle     40f
    xchgq   %r9, %r10
40:
    cmpq    %r11, %r10
    jle     41f
    xchgq   %r10, %r11
41:
    cmpq    %r12, %r11
    jle     42f
    xchgq   %r11, %r12
42:
    
    /* Pass 7 (final) */
    cmpq    %rbx, %rax
    jle     43f
    xchgq   %rax, %rbx
43:
    cmpq    %rcx, %rbx
    jle     44f
    xchgq   %rbx, %rcx
44:
    cmpq    %r8, %rcx
    jle     45f
    xchgq   %rcx, %r8
45:
    cmpq    %r9, %r8
    jle     46f
    xchgq   %r8, %r9
46:
    cmpq    %r10, %r9
    jle     47f
    xchgq   %r9, %r10
47:
    cmpq    %r11, %r10
    jle     48f
    xchgq   %r10, %r11
48:
    cmpq    %r12, %r11
    jle     49f
    xchgq   %r11, %r12
49:
    
    /* Store sorted values back */
    movq    %rax, (%rdx)
    movq    %rbx, 8(%rdx)
    movq    %rcx, 16(%rdx)
    movq    %r8, 24(%rdx)
    movq    %r9, 32(%rdx)
    movq    %r10, 40(%rdx)
    movq    %r11, 48(%rdx)
    movq    %r12, 56(%rdx)
    
    /* Next block */
    incq    %rbx
    jmp     .Lloop_blocks
    
.Ldone:
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size sort8, .-sort8
