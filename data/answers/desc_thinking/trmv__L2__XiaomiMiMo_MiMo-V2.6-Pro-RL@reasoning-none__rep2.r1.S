// trmv: y = L*x for lower triangular L (row-major, n x n)
// rdi = n, rsi = L, rdx = x, rcx = y

.globl trmv
.text

trmv:
    movl    %edi, %eax          // eax = n
    testl   %eax, %eax
    jle     .Lret

    cmpl    $1, %eax
    je      .Ln1

    cmpl    $4, %eax
    je      .Ln4

    cmpl    $8, %eax
    je      .Ln8

    // Generic scalar path
    // rdi = n, rsi = L, rdx = x, rcx = y
    // Use callee-saved registers where needed
    pushq   %rbx
    pushq   %r8                  // will use r8 as y
    // Actually simpler: use rcx as y directly
    // We need: n (loop bound), L ptr, x ptr, y ptr
    // Keep all in registers; loop variables r10d/r11d.

    // rax = n (pushed to stack if needed during imull)
    // Let's use dedicated regs:
    //   ebx = n
    //   rsi = L
    //   rdx = x
    //   rcx = y

    // Reg allocation:
    //   rbx = n
    //   rsi = L base
    //   rdx = x base
    //   rcx = y base
    //   r10d = i (outer), r11d = j (inner)
    //   r8 = row_ptr temp, r9 = col_index temp

    movl    %eax, %ebx          // ebx = n

    xorl    %r10d, %r10d       // i = 0
.Lgi:
    cmpl    %ebx, %r10d
    jge     .Lgi_done

    // row_ptr = L + i*n*8
    movl    %r10d, %r8d
    imull   %ebx, %r8d          // r8d = i*n
    cltq
    leaq    (%rsi, %r8, 8), %rax  // rax = &L[i][0]

    vpxor   %xmm0, %xmm0, %xmm0  // acc = 0

    xorl    %r11d, %r11d       // j = 0
.Lgj:
    cmpl    %r10d, %r11d
    jg      .Lgj_done

    // offset = j * 8
    movl    %r11d, %r8d
    shll    $3, %r8d            // j*8
    cltq

    vmovsd  (%rax, %r8), %xmm1   // L[i][j]
    vmovsd  (%rdx, %r8), %xmm2   // x[j]
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incl    %r11d
    jmp     .Lgj
.Lgj_done:

    movl    %r10d, %r8d
    shll    $3, %r8d
    cltq
    vmovsd  %xmm0, (%rcx, %r8)

    incl    %r10d
    jmp     .Lgi
.Lgi_done:

    popq    %r8
    popq    %rbx
    ret

// =====================================================================
// n == 1
// =====================================================================
.Ln1:
    vmovsd  (%rsi), %xmm0
    vmulsd  (%rdx), %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx)
    ret

// =====================================================================
// n == 4
// =====================================================================
.Ln4:
    // Row 0: only j=0
    vmovsd  0(%rsi), %xmm0
    vmulsd  0(%rdx), %xmm0, %xmm0
    vmovsd  %xmm0, 0(%rcx)

    // Row 1: j=0,1
    vmovsd  32(%rsi), %xmm0
    vmulsd  0(%rdx), %xmm0, %xmm0
    vmovsd  40(%rsi), %xmm1
    vmulsd  8(%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rcx)

    // Row 2: j=0,1,2
    vmovsd  64(%rsi), %xmm0
    vmulsd  0(%rdx), %xmm0, %xmm0
    vmovsd  72(%rsi), %xmm1
    vmulsd  8(%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  80(%rsi), %xmm2
    vmulsd  16(%rdx), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, 16(%rcx)

    // Row 3: j=0,1,2,3
    vmovsd  96(%rsi), %xmm0
    vmulsd  0(%rdx), %xmm0, %xmm0
    vmovsd  104(%rsi), %xmm1
    vmulsd  8(%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  112(%rsi), %xmm2
    vmulsd  16(%rdx), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  120(%rsi), %xmm3
    vmulsd  24(%rdx), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, 24(%rcx)

    ret

// =====================================================================
// n == 8
// =====================================================================
.Ln8:
    // Load x into ymm10 (lanes 0..3), ymm11 (lanes 4..7)
    vmovupd (%rdx), %ymm10
    vmovupd 32(%rdx), %ymm11

    // Row i loop
    xorl    %r10d, %r10d       // i = 0
.Ln8i:
    cmpl    $8, %r10d
    jge     .Ln8_done

    // row_ptr = L + i*64
    movl    %r10d, %eax
    shll    $6, %eax            // i * 64
    cltq
    leaq    (%rsi, %rax), %rdi  // rdi = &L[i][0]

    // We'll compute the full dot product of row with x (all 8 lanes),
    // but mask out lanes j > i using a per-i mask loaded from .rodata.
    vmovupd (%rdi), %ymm0       // row lanes 0..3
    vmovupd 32(%rdi), %ymm1     // row lanes 4..7

    vmulpd  %ymm10, %ymm0, %ymm0
    vmulpd  %ymm11, %ymm1, %ymm1

    // Mask: load from .Lmasks8 + i*64
    movl    %r10d, %eax
    shll    $6, %eax            // i * 64
    cltq
    leaq    .Lmasks8(%rip), %r8
    vmovupd (%r8, %rax), %ymm2       // mask lanes 0..3
    vmovupd 32(%r8, %rax), %ymm3     // mask lanes 4..7

    vandpd  %ymm2, %ymm0, %ymm0
    vandpd  %ymm3, %ymm1, %ymm1

    vaddpd  %ymm1, %ymm0, %ymm0

    // Horizontal sum
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vpermilpd $0x05, %xmm0, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm6

    movl    %r10d, %eax
    shll    $3, %eax
    cltq
    vmovsd  %xmm6, (%rcx, %rax)

    incl    %r10d
    jmp     .Ln8i

.Ln8_done:
    ret

.Lret:
    ret

// =====================================================================
// Read-only data: masks for n==8 case
// =====================================================================
.section .rodata
.align 32
.Lmasks8:
    // i=0: [1,0,0,0, 0,0,0,0]
    .quad   0x3FF0000000000000, 0, 0, 0,  0, 0, 0, 0
    // i=1: [1,1,0,0, 0,0,0,0]
    .quad   0x3FF0000000000000, 0x3FF0000000000000, 0, 0,  0, 0, 0, 0
    // i=2: [1,1,1,0, 0,0,0,0]
    .quad   0x3FF0000000000000, 0x3FF0000000000000, 0x3FF0000000000000, 0,  0, 0, 0, 0
    // i=3: [1,1,1,1, 0,0,0,0]
    .quad   0x3FF0000000000000, 0x3FF0000000000000, 0x3FF0000000000000, 0x3FF0000000000000,  0, 0, 0, 0
    // i=4: [1,1,1,1, 1,0,0,0]
    .quad   0x3FF0000000000000, 0x3FF0000000000000, 0x3FF0000000000000, 0x3FF0000000000000,  0x3FF0000000000000, 0, 0, 0
    // i=5: [1,1,1,1, 1,1,0,0]
    .quad   0x3FF0000000000000, 0x3FF0000000000000, 0x3FF0000000000000, 0x3FF0000000000000,  0x3FF0000000000000, 0x3FF0000000000000, 0, 0
    // i=6: [1,1,1,1, 1,1,1,0]
    .quad   0x3FF0000000000000, 0x3FF0000000000000, 0x3FF0000000000000, 0x3FF0000000000000,  0x3FF0000000000000, 0x3FF0000000000000, 0x3FF0000000000000, 0
    // i=7: [1,1,1,1, 1,1,1,1]
    .quad   0x3FF0000000000000, 0x3FF0000000000000, 0x3FF0000000000000, 0x3FF0000000000000,  0x3FF0000000000000, 0x3FF0000000000000, 0x3FF0000000000000, 0x3FF0000000000000
