    .section .rodata
    .align 8
.Ltwo:
    .double 2.0
.Leighth:
    .double 0.125

    .text

# One sweep of the stencil from \src to \dst.
# Uses: rsi=n, r8=row stride (bytes), r9=plane stride (bytes),
#       r12=-r9, r13=-r8, ymm14=0.125, ymm15=2.0
.macro SWEEP src, dst
    movq    %r9, %rbp               # ioff = 1 * plane stride
    leaq    -2(%rsi), %r14          # i count
.Li\@:
    leaq    8(%rbp,%r8), %rbx       # off = i*si + 1*sj + 8
    leaq    -2(%rsi), %r15          # j count
.Lj\@:
    leaq    (\src,%rbx), %r10
    leaq    (\dst,%rbx), %r11
    leaq    -2(%rsi), %rax          # k count
    cmpq    $4, %rax
    jb      .Ls\@
.Lv\@:
    vmovupd (%r10), %ymm0                   # c
    vmulpd  %ymm15, %ymm0, %ymm2            # 2c
    vmovupd (%r10,%r9), %ymm1
    vsubpd  %ymm2, %ymm1, %ymm1
    vaddpd  (%r10,%r12), %ymm1, %ymm1
    vmulpd  %ymm14, %ymm1, %ymm1
    vmovupd (%r10,%r8), %ymm3
    vsubpd  %ymm2, %ymm3, %ymm3
    vaddpd  (%r10,%r13), %ymm3, %ymm3
    vmulpd  %ymm14, %ymm3, %ymm3
    vmovupd 8(%r10), %ymm4
    vsubpd  %ymm2, %ymm4, %ymm4
    vaddpd  -8(%r10), %ymm4, %ymm4
    vmulpd  %ymm14, %ymm4, %ymm4
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r11)
    addq    $32, %r10
    addq    $32, %r11
    subq    $4, %rax
    cmpq    $4, %rax
    jae     .Lv\@
.Ls\@:
    testq   %rax, %rax
    jz      .Ld\@
.Lsl\@:
    vmovsd  (%r10), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm2
    vmovsd  (%r10,%r9), %xmm1
    vsubsd  %xmm2, %xmm1, %xmm1
    vaddsd  (%r10,%r12), %xmm1, %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1
    vmovsd  (%r10,%r8), %xmm3
    vsubsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%r10,%r13), %xmm3, %xmm3
    vmulsd  %xmm14, %xmm3, %xmm3
    vmovsd  8(%r10), %xmm4
    vsubsd  %xmm2, %xmm4, %xmm4
    vaddsd  -8(%r10), %xmm4, %xmm4
    vmulsd  %xmm14, %xmm4, %xmm4
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r11)
    addq    $8, %r10
    addq    $8, %r11
    decq    %rax
    jnz     .Lsl\@
.Ld\@:
    addq    %r8, %rbx
    decq    %r15
    jnz     .Lj\@
    addq    %r9, %rbp
    decq    %r14
    jnz     .Li\@
.endm

    .globl  heat3d
    .type   heat3d, @function
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    leaq    0(,%rsi,8), %r8         # row stride bytes = n*8
    movq    %r8, %r9
    imulq   %rsi, %r9               # plane stride bytes = n*n*8
    movq    %r9, %r12
    negq    %r12
    movq    %r8, %r13
    negq    %r13

    vbroadcastsd .Leighth(%rip), %ymm14
    vbroadcastsd .Ltwo(%rip), %ymm15

.Lt_loop:
    SWEEP   %rdx, %rcx
    SWEEP   %rcx, %rdx
    decq    %rdi
    jnz     .Lt_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   heat3d, .-heat3d

    .section .note.GNU-stack,"",@progbits
