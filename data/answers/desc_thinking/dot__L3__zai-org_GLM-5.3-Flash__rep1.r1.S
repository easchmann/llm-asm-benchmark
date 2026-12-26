    .text
    .globl dot
    .type  dot, @function

# System V AMD64:
#   n -> %rdi, x -> %rsi, y -> %rdx, result -> %xmm0
#
# Strategy:
#   8 doubles per iteration with a 256-bit accumulator (AVX)
#   4 doubles per iteration with a 128-bit accumulator (SSE2 width via VEX)
#   2 doubles per iteration with the same 128-bit accumulator
#   1 double at a time for the tail
#   then a clean horizontal reduction.
dot:
    vpxor    %ymm8, %ymm8, %ymm8        # ymm8 = 256-bit accumulator
    vpxor    %xmm9, %xmm9, %xmm9        # xmm9 = 128-bit accumulator
    movq     %rdi, %rax                 # rax = remaining count

.Lloop8:
    # --- main loop: 8 doubles (32 bytes) per iteration ---
    cmpq     $8, %rax
    jb       .Lloop4
    vmovupd  (%rsi), %ymm0
    vmovupd  (%rdx), %ymm1
    vmulpd   %ymm1, %ymm0, %ymm0
    vaddpd   %ymm0, %ymm8, %ymm8
    addq     $32, %rsi
    addq     $32, %rdx
    subq     $8, %rax
    jmp      .Lloop8

.Lloop4:
    # --- middle loop: 4 doubles (16 bytes) per iteration ---
    cmpq     $4, %rax
    jb       .Lloop2
    vmovupd  (%rsi), %xmm0
    vmovupd  (%rdx), %xmm1
    vmulpd   %xmm1, %xmm0, %xmm0
    vaddpd   %xmm0, %xmm9, %xmm9
    addq     $16, %rsi
    addq     $16, %rdx
    subq     $4, %rax
    jmp      .Lloop4

.Lloop2:
    # --- 2 doubles (16 bytes) per iteration ---
    cmpq     $2, %rax
    jb       .Lreduce
    vmovupd  (%rsi), %xmm0
    vmovupd  (%rdx), %xmm1
    vmulpd   %xmm1, %xmm0, %xmm0
    vaddpd   %xmm0, %xmm9, %xmm9
    addq     $16, %rsi
    addq     $16, %rdx
    subq     $2, %rax
    jmp      .Lloop2

.Lreduce:
    # Collapse the 256-bit accumulator into xmm8:
    # high 128 lanes first, then add the 128-bit accumulator on top.
    vextractf128 $1, %ymm8, %xmm2
    vaddpd   %xmm2, %xmm8, %xmm8        # each lane now holds a lane-partial sum
    vaddpd   %xmm9, %xmm8, %xmm8        # fold in the 128-bit loop accumulator

    # Horizontal sum: both lanes combined into the low 64 bits.
    vunpckhpd %xmm8, %xmm8, %xmm2       # xmm2 low = high lane of xmm8
    vaddsd   %xmm2, %xmm8, %xmm0        # xmm0 low = total of vector partials

.Lloop1:
    # --- tail loop: remaining elements, one at a time ---
    testq    %rax, %rax
    je       .Ldone
    vmovsd   (%rsi), %xmm1
    vmulsd   (%rdx), %xmm1, %xmm1
    vaddsd   %xmm1, %xmm0, %xmm0
    addq     $8, %rsi
    addq     $8, %rdx
    subq     $1, %rax
    jmp      .Lloop1

.Ldone:
    ret

    .size dot, .-dot
