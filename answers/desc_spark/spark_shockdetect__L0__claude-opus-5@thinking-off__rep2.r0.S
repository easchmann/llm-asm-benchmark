    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function

// void spark_shockdetect(long n, const double *q, double tiny, long *shock)
//   n     -> %rdi
//   q     -> %rsi
//   tiny  -> %xmm0
//   shock -> %rdx
//
// Cell i occupies q[7*(i+1) .. 7*(i+1)+6], 56 bytes per cell.
//   offset  0 DENS, 8 VELX, 16 VELY, 24 VELZ, 32 PRES, 40 GAMC, 48 RHOE
//
// Rolling window of (pressure, sound speed) for cells i-1, i, i+1:
//   xmm1/xmm2 = p/c of cell i-1
//   xmm3/xmm4 = p/c of cell i
//   xmm5/xmm6 = p/c of cell i+1

spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rsi, %rcx               // %rcx = base of cell (i-1), starts at cell -1

    // ---- p,c of cell -1 ----
    movsd   32(%rcx), %xmm1          // PRES
    movsd   (%rcx), %xmm7            // DENS
    maxsd   %xmm0, %xmm7             // max(dens, tiny)
    movsd   40(%rcx), %xmm2          // GAMC
    mulsd   %xmm1, %xmm2             // gamc*pres
    divsd   %xmm7, %xmm2
    sqrtsd  %xmm2, %xmm2

    // ---- p,c of cell 0 ----
    movsd   88(%rcx), %xmm3          // 56 + 32
    movsd   56(%rcx), %xmm7
    maxsd   %xmm0, %xmm7
    movsd   96(%rcx), %xmm4          // 56 + 40
    mulsd   %xmm3, %xmm4
    divsd   %xmm7, %xmm4
    sqrtsd  %xmm4, %xmm4

    movsd   .Lhalf(%rip), %xmm8      // 0.5
    movsd   .Lptone(%rip), %xmm9     // 0.1
    movapd  .Labsmask(%rip), %xmm15  // abs mask

    xorq    %r8, %r8                 // i = 0

    .p2align 4
.Lloop:
    // ---- p,c of cell i+1 (base = %rcx + 112) ----
    movsd   144(%rcx), %xmm5         // 112 + 32  PRES
    movsd   112(%rcx), %xmm7         // DENS
    maxsd   %xmm0, %xmm7
    movsd   152(%rcx), %xmm6         // 112 + 40  GAMC
    mulsd   %xmm5, %xmm6
    divsd   %xmm7, %xmm6
    sqrtsd  %xmm6, %xmm6

    // minp = min(p(i-1), p(i), p(i+1)); minc likewise
    movapd  %xmm1, %xmm10
    minsd   %xmm3, %xmm10
    minsd   %xmm5, %xmm10
    movapd  %xmm2, %xmm11
    minsd   %xmm4, %xmm11
    minsd   %xmm6, %xmm11

    // divv = 0.5 * (VELX(i+1) - VELX(i-1))
    movsd   120(%rcx), %xmm12        // 112 + 8
    subsd   8(%rcx), %xmm12
    mulsd   %xmm8, %xmm12

    // gradp = |0.5 * (PRES(i+1) - PRES(i-1))|
    movapd  %xmm5, %xmm13
    subsd   %xmm1, %xmm13
    mulsd   %xmm8, %xmm13
    andpd   %xmm15, %xmm13

    // cond1: 0.5*minp <= gradp
    mulsd   %xmm8, %xmm10
    cmpsd   $2, %xmm13, %xmm10       // xmm10 = (0.5*minp <= gradp) ? all1 : 0

    // cond2: divv <= -(0.1*minc)
    mulsd   %xmm9, %xmm11
    xorpd   %xmm14, %xmm14
    subsd   %xmm11, %xmm14           // -(0.1*minc)
    cmpsd   $2, %xmm14, %xmm12       // xmm12 = (divv <= -(0.1*minc)) ? all1 : 0

    andpd   %xmm12, %xmm10
    movq    %xmm10, %r9
    xorl    %eax, %eax
    testq   %r9, %r9
    setne   %al
    movq    %rax, (%rdx,%r8,8)

    // slide window
    movapd  %xmm3, %xmm1
    movapd  %xmm4, %xmm2
    movapd  %xmm5, %xmm3
    movapd  %xmm6, %xmm4

    addq    $56, %rcx
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lloop

.Ldone:
    ret

    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 16
.Labsmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
    .align 8
.Lhalf:
    .double 0.5
.Lptone:
    .double 0.1

    .section .note.GNU-stack,"",@progbits
