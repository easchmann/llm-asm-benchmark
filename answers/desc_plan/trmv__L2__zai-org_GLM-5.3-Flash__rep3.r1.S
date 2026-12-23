# void trmv(long n, const double *L, const double *x, double *y)
# y = L x, L lower-triangular n x n, row-major; only j <= i used.
# GNU assembler, AT&T syntax, System V x86-64. Uses AVX1 (no FMA, no AVX-512).

    .text
    .globl trmv
    .align 16
trmv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments
    movq    %rdi, %rbx              # rbx = n
    movq    %rsi, %r12              # r12 = base of current row of L
    movq    %rdx, %r13              # r13 = base of x
    movq    %rcx, %r14              # r14 = cursor into y (y[i])
    movq    $1, %r15                # r15 = m = i+1, valid element count of row

    leaq    masktab(%rip), %r11     # r11 = address of mask table

.Lrow_loop:
    # Set up scratch for this row: rax = element count, rdx = L cursor, rsi = x cursor
    movq    %r15, %rax
    movq    %r12, %rdx
    movq    %r13, %rsi
    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator = 0

.Lvec_loop:
    cmpq    $4, %rax
    jb      .Ltail

    # Full 4-wide chunk: all four L entries are within the row's valid run
    # (indices < m <= n, j <= i), and all four x entries are in bounds.
    vmovupd (%rdx), %ymm1           # L[i*n+j .. j+3]
    vmovupd (%rsi), %ymm2           # x[j .. j+3]
    vmulpd  %ymm2, %ymm1, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $32, %rdx
    addq    $32, %rsi
    subq    $4, %rax
    jmp     .Lvec_loop

.Ltail:
    testq   %rax, %rax
    jz      .Lhreduce               # no tail if m % 4 == 0

    # Tail chunk of r = 1..3 elements. Masked loads fault-suppress and zero the
    # lanes beyond the row length, so above-diagonal garbage (and reads past
    # the end of L or x) can never reach the accumulator.
    shlq    $5, %rax                # each mask entry is 32 bytes
    vmovupd (%r11,%rax), %ymm3      # ymm3 = lane-enable mask
    vmaskmovpd (%rdx), %ymm3, %ymm1 # masked load of L row chunk
    vmaskmovpd (%rsi), %ymm3, %ymm2 # masked load of x chunk
    vmulpd  %ymm2, %ymm1, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

.Lhreduce:
    # Horizontal sum of 4 lanes
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm1     # lane0 += lane2, lane1 += lane3
    vhaddpd %xmm1, %xmm1, %xmm1     # both lanes = total sum
    vmovsd  %xmm1, (%r14)           # y[i] = sum

    # Advance to next row: L row stride = 8*n bytes, y stride = 8 bytes
    leaq    (%r12,%rbx,8), %r12
    addq    $8, %r14
    incq    %r15
    cmpq    %rbx, %r15
    jbe     .Lrow_loop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
    .align 32
# vmaskmovpd lane-enable masks: a lane is enabled iff the SIGN BIT of the
# corresponding mask element is set. Active lanes therefore use the bit
# pattern 0xFFFFFFFFFFFFFFFF (e.g. -1.0); inactive lanes use 0.0.
masktab:
    # index 0 (all lanes active; unused because the tail is skipped when r==0,
    # kept so indexing is uniform with the tail count)
    .quad 0xFFFFFFFFFFFFFFFF, 0xFFFFFFFFFFFFFFFF, 0xFFFFFFFFFFFFFFFF, 0xFFFFFFFFFFFFFFFF
    # index 1: lane 0 active
    .quad 0xFFFFFFFFFFFFFFFF, 0, 0, 0
    # index 2: lanes 0,1 active
    .quad 0xFFFFFFFFFFFFFFFF, 0xFFFFFFFFFFFFFFFF, 0, 0
    # index 3: lanes 0,1,2 active
    .quad 0xFFFFFFFFFFFFFFFF, 0xFFFFFFFFFFFFFFFF, 0xFFFFFFFFFFFFFFFF, 0
