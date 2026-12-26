    .text
    .globl trmv
    .type   trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
#   rdi = n, rsi = L, rdx = x, rcx = y
#
# y[i] = sum_{j=0..i} L[i*n+j] * x[j]

trmv:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r8            # n
    movq    %rsi, %r9            # L row pointer (advances by n*8)
    movq    %rdx, %r10           # x base
    movq    %rcx, %r11           # y base

    movq    %r8, %r12
    shlq    $3, %r12             # rowstride = n*8 bytes

    xorq    %r13, %r13           # i = 0

.Lrow_loop:
    # length of this row's dot product: m = i+1
    leaq    1(%r13), %r14        # m
    movq    %r10, %rbx           # xp = x
    movq    %r9,  %rbp           # lp = row base

    vxorpd  %xmm0, %xmm0, %xmm0  # acc0 (ymm0)
    vxorpd  %xmm1, %xmm1, %xmm1  # acc1 (ymm1)
    vxorpd  %xmm2, %xmm2, %xmm2  # acc2 (ymm2)
    vxorpd  %xmm3, %xmm3, %xmm3  # acc3 (ymm3)

    movq    %r14, %r15           # remaining count
    cmpq    $16, %r15
    jb      .Ltail8

.Lloop16:
    vmovupd   0(%rbp), %ymm4
    vmovupd  32(%rbp), %ymm5
    vmovupd  64(%rbp), %ymm6
    vmovupd  96(%rbp), %ymm7
    vmulpd    0(%rbx), %ymm4, %ymm4
    vmulpd   32(%rbx), %ymm5, %ymm5
    vmulpd   64(%rbx), %ymm6, %ymm6
    vmulpd   96(%rbx), %ymm7, %ymm7
    vaddpd   %ymm4, %ymm0, %ymm0
    vaddpd   %ymm5, %ymm1, %ymm1
    vaddpd   %ymm6, %ymm2, %ymm2
    vaddpd   %ymm7, %ymm3, %ymm3
    addq     $128, %rbp
    addq     $128, %rbx
    subq     $16, %r15
    cmpq     $16, %r15
    jae      .Lloop16

.Ltail8:
    cmpq    $8, %r15
    jb      .Ltail4
    vmovupd   0(%rbp), %ymm4
    vmovupd  32(%rbp), %ymm5
    vmulpd    0(%rbx), %ymm4, %ymm4
    vmulpd   32(%rbx), %ymm5, %ymm5
    vaddpd   %ymm4, %ymm0, %ymm0
    vaddpd   %ymm5, %ymm1, %ymm1
    addq    $64, %rbp
    addq    $64, %rbx
    subq    $8, %r15

.Ltail4:
    cmpq    $4, %r15
    jb      .Lreduce
    vmovupd   0(%rbp), %ymm4
    vmulpd    0(%rbx), %ymm4, %ymm4
    vaddpd   %ymm4, %ymm2, %ymm2
    addq    $32, %rbp
    addq    $32, %rbx
    subq    $4, %r15

.Lreduce:
    # combine the four accumulators
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    # masked tail: r15 in {0,1,2,3}
    testq   %r15, %r15
    je      .Lhsum
    leaq    .Lmasktab(%rip), %rax
    movq    %r15, %rdi
    shlq    $5, %rdi             # 32 bytes per mask entry
    vmovupd (%rax,%rdi), %ymm7   # mask
    vmaskmovpd 0(%rbp), %ymm7, %ymm4
    vmaskmovpd 0(%rbx), %ymm7, %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

.Lhsum:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%r13,8)

    addq    %r12, %r9            # next row
    incq    %r13
    cmpq    %r8, %r13
    jb      .Lrow_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
.Ldone:
    ret

    .size   trmv, .-trmv

    .section .rodata
    .align  32
.Lmasktab:
    # entry k (k = 0..3): first k lanes = all ones (load), rest zero
    .quad   0, 0, 0, 0                                     # k = 0
    .quad   -1, 0, 0, 0                                    # k = 1
    .quad   -1, -1, 0, 0                                   # k = 2
    .quad   -1, -1, -1, 0                                  # k = 3
