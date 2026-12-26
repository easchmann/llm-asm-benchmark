/*
 * heat3d: 3D heat equation update using 7-point stencil (Laplacian + identity)
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * For each timestep:
 *   B[i,j,k] = 0.25*A[i,j,k] + 0.125*(sum of 6 neighbors)  for interior points
 *   A[i,j,k] = 0.25*B[i,j,k] + 0.125*(sum of 6 neighbors)  for interior points
 *
 * Memory layout: A and B are n x n x n, last index fastest.
 * Index: (i*n + j)*n + k
 *
 * System V x86-64 calling convention:
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 */

    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r8
    pushq   %rbx

    /*
     * Register assignments:
     *   rdi  = tsteps (outer loop counter, decremented)
     *   r12  = n (dimension)
     *   rdx  = A (base pointer)
     *   rcx  = B (base pointer)
     *
     * For each pass (A->B or B->A):
     *   r13  = i index
     *   r14  = j index
     *   r15  = k index (for scalar tail; vector loop uses pointer arithmetic)
     *   rbx  = current base pointer for source (swapped each pass)
     *   r8   = current base pointer for dest (swapped each pass)
     *
     * Constants:
     *   xmm14 / ymm14 = 0.125 (1/8)
     *   xmm15 / ymm15 = 0.25  (1/4)
     */

    /* Load constants */
    movsd   0(%rip), %xmm0
    /* We'll just use immediates or load from a data section.
       Actually, let's use vcvtsd2sd or just build the constant.
       0.125 = 1/8 = 0x3FC0000000000000
       0.25  = 1/4 = 0x3FC0000000000000? No.
       0.25  = 2^-2 = 0x3FC0000000000000? Let me check.
       0.5   = 0x3FE0000000000000
       0.25  = 0x3FD0000000000000
       0.125 = 0x3FC0000000000000
    */

    /* Build 0.125 in xmm14 */
    movq    $0x3fc0000000000000, %rax
    movq    %rax, (%rsp)  /* temp storage, or use lea? Better to use a proper way */
    /* Actually, let's just use a data label or immediate load.
       In AT&T, we can't directly mov an immediate double into an xmm without a memory operand.
       Let's create local labels for the constants.
    */

    /* Use a cleaner approach: load from local data */
    /* We'll define .data or .rodata, but for simplicity, use movq + movq to build in memory,
       or use the following trick with vcvtsd2sd.
       Simplest: use .Ldata section or just hardcode the 64-bit value into a stack slot.
    */

    /* Let's define the constants at the end of the file as local labels */
    /* For now, I'll use a stack-allocated temp or just rely on the fact that we can do:
       movq imm, (%rsp); movsd (%rsp), %xmmX
    */

    movq    $0x3fc0000000000000, %rax  /* 0.125 */
    movq    $0x3fd0000000000000, %rbx  /* 0.25  - but rbx is used! Use r11? r11 is caller-saved, OK for setup */
    /* Actually, let's use r9 and r10 which are also caller-saved and not used in the ABI args for this call */
    /* System V: rdi, rsi, rdx, rcx, r8, r9 are arg registers. r10, r11 are caller-saved temps. */
    /* I'll use r10 and r11 for the constant setup temporarily. */

    movq    $0x3fc0000000000000, %r10  /* 0.125 */
    movq    $0x3fd0000000000000, %r11  /* 0.25  */
    movq    %r10, (%rsp)
    movq    %r11, 8(%rsp)
    movsd   (%rsp), %xmm14
    movsd   8(%rsp), %xmm15

    /* Broadcast to ymm if AVX is available. The problem says we may use AVX/AVX2.
       Let's assume we can use 128-bit SSE2 for safety, or we can check.
       The requirement says "You may use SSE2, AVX and AVX2". Let's use SSE2 (128-bit) for
       maximum portability and correctness without assuming AVX support at compile time
       unless we add a target attribute. Since this is a .S file, we can use .intel_syntax
       or specify attributes. Let's stick to SSE2 (128-bit) for the core loop to be safe,
       or use YMM with .arch attributes.
       
       Actually, to maximize performance and since AVX2 is allowed, let's use 256-bit YMM
       with the assumption that the target supports AVX2. I'll add .arch attributes.
    */
    
    /* Let's just use SSE2 (128-bit, 4 doubles) for simplicity and correctness.
       This avoids needing runtime dispatch and is always available.
       V = 4 doubles per vector.
    */

    movsd   (%rsp), %xmm14  /* 0.125 */
    movsd   8(%rsp), %xmm15  /* 0.25  */
    /* Broadcast xmm14 to all 4 lanes? No, movsd only moves one double.
       Use shufpd to broadcast.
    */
    movlpd  %xmm14, %xmm0
    unpcklpd %xmm0, %xmm0   /* broadcast lower lane to all 4 */
    movd    %xmm0, %xmm14   /* xmm14 = [0.125, 0.125, 0.125, 0.125] */

    movlpd  %xmm15, %xmm0
    unpcklpd %xmm0, %xmm0   /* broadcast lower lane to all 4 */
    movd    %xmm0, %xmm15   /* xmm15 = [0.25, 0.25, 0.25, 0.25] */

    /* Save n */
    movq    %rsi, %r12

    /* rdi = tsteps, we'll use it as the outer loop counter */
    testq   %rdi, %rdi
    jle     .Lend

.Louter:
    /*
     * Pass 1: A -> B
     * src = A (rdx), dst = B (rcx)
     */
    movq    %rdx, %rbx      /* src = A */
    movq    %rcx, %r8       /* dst = B */

    /* i loop: i from 1 to n-2 */
    /* We'll use r13 = i, starting at 1, ending at n-2 */
    movl    $1, %r13d
    movq    %r12, %rax
    leaq    -2(%rax), %r11   /* r11 = n-2, this is the upper bound for i */
    /* Note: r11 was used for constants, but constants are now in xmm14/xmm15, so r11 is free */

.Li_loop1:
    /* j loop: j from 1 to n-2 */
    movl    $1, %r14d

.Lj_loop1:
    /* k loop: k from 1 to n-2 */
    /* Vectorized: process 4 doubles at a time (SSE2) */
    /* Start address for k=1: base + (i*n*n + j*n + 1) * 8 */
    
    /* Compute base offset for (i, j, 1) */
    movq    %r12, %rax
    mulq    %rax               /* rax = n*n */
    mulq    %r13               /* rax = i*n*n */
    movq    %r12, %rcx
    imulq   %r14, %rcx         /* rcx = j*n */
    addq    %rcx, %rax         /* rax = i*n*n + j*n */
    leaq    1(%rax), %rax      /* rax = i*n*n + j*n + 1 */
    salq    $3, %rax           /* rax *= 8, byte offset */
    leaq    (%rbx, %rax), %r9  /* r9 = src + offset for k=1 */
    
    /* Now we need to iterate k from 1 to n-2.
       Number of elements = n-2.
       Vector size = 4 doubles = 32 bytes.
       We can do vector loads as long as we have at least 4 consecutive elements
       starting at k such that k+3 <= n-2, i.e., k <= n-5.
       Also need k >= 1.
       So vector loop: k from 1 to n-5 (inclusive), step 4.
       Scalar tail: remaining elements.
    */
    
    /* Compute number of elements to process: n-2 */
    movq    %r12, %rax
    leaq    -2(%rax), %rax    /* rax = n-2 = total k elements */
    movq    %rax, %r10        /* r10 = remaining elements */
    
    testq   %r10, %r10
    jle     .Lj_end1

    /* r9 points to k=1. Let's call this the current k pointer */
    /* We'll use a loop that processes 4 elements at a time while possible */
    
    /* Check if we can do a vector iteration: need at least 4 elements left */
    /* Also, the vector starting at current k must not go past n-2.
       If remaining >= 4, and current k + 3 <= n-2, we can do it.
       Since we start at k=1 and go up, and remaining = n-2 - (k-1),
       if remaining >= 4, then k <= n-5, so k+3 <= n-2. Good.
    */
    
.Lvec_loop1:
    /* Load 7 vectors from src */
    /* r9 = src + (i*n*n + j*n + k)*8 where k is current */
    
    movapd  -8(%r9), %xmm0      /* k-1 neighbor (4 doubles starting at k-1) */
    movapd  (%r9), %xmm1        /* center (4 doubles at k) */
    movapd  8(%r9), %xmm2       /* k+1 neighbor (4 doubles starting at k+1) */
    
    /* j-1 and j+1 neighbors: offset by ±n*8 bytes */
    movq    %r12, %rax
    salq    $3, %rax             /* rax = n*8 */
    movapd  -8(%r9, %rax), %xmm3   /* j-1, but need to shift by 8 too for k-1? 
                                     No: the vector for j-1 starts at the same k.
                                     Address: base + (i*n*n + (j-1)*n + k)*8
                                     = (src + (i*n*n + j*n + k)*8) - n*8
                                     = r9 - n*8
                                     So load 4 doubles at r9 - n*8 */
    movapd  (%r9, %rax), %xmm4    /* j+1: r9 + n*8 */
    
    /* i-1 and i+1 neighbors: offset by ±n*n*8 bytes */
    movq    %r12, %rax
    mulq    %rax                 /* rax = n*n */
    salq    $3, %rax             /* rax = n*n*8 */
    movapd  (%r9, -%rax), %xmm5  /* i-1: r9 - n*n*8 */
    movapd  (%r9, %rax), %xmm6   /* i+1: r9 + n*n*8 */
    
    /* Compute: sum = xmm0 + xmm2 + xmm3 + xmm4 + xmm5 + xmm6 */
    /* Use xmm7 as scratch */
    addpd   %xmm2, %xmm0         /* xmm0 = k-1 + k+1 */
    addpd   %xmm3, %xmm0         /* xmm0 += j-1 */
    addpd   %xmm4, %xmm0         /* xmm0 += j+1 */
    addpd   %xmm5, %xmm0         /* xmm0 += i-1 */
    addpd   %xmm6, %xmm0         /* xmm0 += i+1 */
    
    /* result = center * 0.25 + sum * 0.125 */
    /* xmm1 = center, xmm0 = sum */
    mulpd   %xmm15, %xmm1        /* xmm1 = center * 0.25 */
    mulpd   %xmm14, %xmm0        /* xmm0 = sum * 0.125 */
    addpd   %xmm1, %xmm0         /* xmm0 = result */
    
    /* Store to dst */
    movq    %r8, %rax
    /* dst address = r8 + (i*n*n + j*n + k)*8 */
    /* We have r9 = src + offset, and src=rbx. 
       dst offset is the same index, so:
       dst_addr = r8 + (r9 - rbx)
    */
    movapd  %xmm0, -(%r8, %rax, 1)  /* This won't work, need proper addressing */
    
    /* Let me recompute: we know the byte offset is in r9 - rbx */
    movq    %r9, %rax
    subq    %rbx, %rax           /* rax = byte offset */
    movapd  %xmm0, (%r8, %rax)   /* store to dst + offset */
    
    /* Advance r9 by 32 bytes (4 doubles) */
    addq    $32, %r9
    leaq    -4(%r10), %r10       /* r10 -= 4 */
    cmpq    $4, %r10
    jge     .Lvec_loop1

.Lscalar_tail1:
    /* Handle remaining 1-3 elements scalarly */
    testq   %r10, %r10
    jle     .Lj_end1
    
.Lscalar_loop1:
    /* r9 points to the current scalar element at index k */
    /* Compute index for this element */
    /* r9 - rbx gives byte offset, /8 gives linear index */
    movq    %r9, %rax
    subq    %rbx, %rax
    shrq    $3, %rax             /* rax = linear index */
    
    /* Load 6 neighbors and center */
    movsd   -8(%r9), %xmm0       /* k-1 */
    movsd   (%r9), %xmm1         /* center */
    movsd   8(%r9), %xmm2        /* k+1 */
    
    movq    %r12, %r10
    salq    $3, %r10             /* r10 = n*8 */
    movsd   (%r9, -%r10), %xmm3  /* j-1 */
    movsd   (%r9, %r10), %xmm4   /* j+1 */
    
    movq    %r12, %rax
    mulq    %rax
    salq    $3, %rax             /* rax = n*n*8 */
    movsd   (%r9, -%rax), %xmm5  /* i-1 */
    movsd   (%r9, %rax), %xmm6   /* i+1 */
    
    /* sum */
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    addsd   %xmm5, %xmm0
    addsd   %xmm6, %xmm0
    
    /* result = center * 0.25 + sum * 0.125 */
    mulsd   %xmm15, %xmm1        /* center * 0.25 */
    mulsd   %xmm14, %xmm0        /* sum * 0.125 */
    addsd   %xmm1, %xmm0         /* result */
    
    /* Store */
    movq    %r9, %rax
    subq    %rbx, %rax
    movsd   %xmm0, (%r8, %rax)
    
    addq    $8, %r9
    decq    %r10
    jne     .Lscalar_loop1

.Lj_end1:
    /* Next j */
    leaq    1(%r14), %r14
    cmpq    %r11, %r14
    jle     .Lj_loop1

    /* Next i */
    leaq    1(%r13), %r13
    cmpq    %r11, %r13
    jle     .Li_loop1

    /*
     * Pass 2: B -> A
     * src = B (rcx), dst = A (rdx)
     */
    movq    %rcx, %rbx      /* src = B */
    movq    %rdx, %r8       /* dst = A */

    /* i loop */
    movl    $1, %r13d

.Li_loop2:
    movl    $1, %r14d

.Lj_loop2:
    /* Compute base offset for (i, j, 1) */
    movq    %r12, %rax
    mulq    %rax               /* n*n */
    mulq    %r13               /* i*n*n */
    movq    %r12, %rcx
    imulq   %r14, %rcx         /* j*n */
    addq    %rcx, %rax         /* i*n*n + j*n */
    leaq    1(%rax), %rax      /* + 1 */
    salq    $3, %rax           /* * 8 */
    leaq    (%rbx, %rax), %r9  /* src pointer for k=1 */
    
    movq    %r12, %rax
    leaq    -2(%rax), %r10    /* remaining = n-2 */
    
    testq   %r10, %r10
    jle     .Lj_end2

.Lvec_loop2:
    movapd  -8(%r9), %xmm0
    movapd  (%r9), %xmm1
    movapd  8(%r9), %xmm2
    
    movq    %r12, %rax
    salq    $3, %rax
    movapd  -8(%r9, %rax), %xmm3
    movapd  (%r9, %rax), %xmm4
    
    movq    %r12, %rax
    mulq    %rax
    salq    $3, %rax
    movapd  (%r9, -%rax), %xmm5
    movapd  (%r9, %rax), %xmm6
    
    addpd   %xmm2, %xmm0
    addpd   %xmm3, %xmm0
    addpd   %xmm4, %xmm0
    addpd   %xmm5, %xmm0
    addpd   %xmm6, %xmm0
    
    mulpd   %xmm15, %xmm1
    mulpd   %xmm14, %xmm0
    addpd   %xmm1, %xmm0
    
    movq    %r9, %rax
    subq    %rbx, %rax
    movapd  %xmm0, (%r8, %rax)
    
    addq    $32, %r9
    leaq    -4(%r10), %r10
    cmpq    $4, %r10
    jge     .Lvec_loop2

.Lscalar_tail2:
    testq   %r10, %r10
    jle     .Lj_end2

.Lscalar_loop2:
    movq    %r9, %rax
    subq    %rbx, %rax
    shrq    $3, %rax
    
    movsd   -8(%r9), %xmm0
    movsd   (%r9), %xmm1
    movsd   8(%r9), %xmm2
    
    movq    %r12, %r10
    salq    $3, %r10
    movsd   (%r9, -%r10), %xmm3
    movsd   (%r9, %r10), %xmm4
    
    movq    %r12, %rax
    mulq    %rax
    salq    $3, %rax
    movsd   (%r9, -%rax), %xmm5
    movsd   (%r9, %rax), %xmm6
    
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    addsd   %xmm5, %xmm0
    addsd   %xmm6, %xmm0
    
    mulsd   %xmm15, %xmm1
    mulsd   %xmm14, %xmm0
    addsd   %xmm1, %xmm0
    
    movq    %r9, %rax
    subq    %rbx, %rax
    movsd   %xmm0, (%r8, %rax)
    
    addq    $8, %r9
    decq    %r10
    jne     .Lscalar_loop2

.Lj_end2:
    leaq    1(%r14), %r14
    cmpq    %r11, %r14
    jle     .Lj_loop2

    leaq    1(%r13), %r13
    cmpq    %r11, %r13
    jle     .Li_loop2

    /* End of one timestep */
    leaq    -1(%rdi), %rdi
    testq   %rdi, %rdi
    jgt     .Louter

.Lend:
    popq    %rbx
    popq    %r8
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size heat3d, .-heat3d
