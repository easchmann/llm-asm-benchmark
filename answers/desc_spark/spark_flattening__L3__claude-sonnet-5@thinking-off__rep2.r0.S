.text
.globl spark_flattening
.type spark_flattening,@function

.section .rodata
.align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.align 8
.Lminbeta:
    .double 1e-99
.Lc85:
    .double 0.85
.Lc75:
    .double 0.75
.Lc25:
    .double 0.25
.Linvhi:
    .double 10.0
.Linvlo:
    .double 2.0
.Lzero:
    .double 0.0
.Lone:
    .double 1.0

.text
# void spark_flattening(long n, const double *q, double *flat)
# rdi=n, rsi=q, rdx=flat
spark_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15        # n
    movq    %rsi, %r14        # q base pointer
    movq    %rdx, %r13        # flat base pointer

    movq    $-1, %rbx
    call    .Lcompute_val
    movapd  %xmm0, %xmm8      # val_m1

    movq    $0, %rbx
    call    .Lcompute_val
    movapd  %xmm0, %xmm9      # val_0

    movq    $1, %rbx
    call    .Lcompute_val
    movapd  %xmm0, %xmm10     # val_1

    xorq    %r12, %r12        # i = 0

.Lloop:
    cmpq    %r15, %r12
    jge     .Lend_loop

    movapd  %xmm8, %xmm0
    minsd   %xmm9, %xmm0
    minsd   %xmm10, %xmm0
    movsd   %xmm0, (%r13, %r12, 8)

    incq    %r12
    cmpq    %r15, %r12
    jge     .Lend_loop

    movapd  %xmm9, %xmm8
    movapd  %xmm10, %xmm9

    leaq    1(%r12), %rbx
    call    .Lcompute_val
    movapd  %xmm0, %xmm10

    jmp     .Lloop

.Lend_loop:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    retq

.Ldone:
    retq

# .Lcompute_val
# Input: rbx = j (signed 64-bit cell index, range [-1, n])
# q base pointer in %r14. Cell c is located at byte offset (c+3)*56 from base.
# Field offsets within a cell: rho=0, vx=8, vy=16, vz=24, p=32, gamma=40, e=48
# Returns the flattening value for index j in xmm0.
# Clobbers: rax, xmm0-xmm7. Does not touch xmm8,xmm9,xmm10 or any preserved GPR.
.Lcompute_val:
    leaq    3(%rbx), %rax
    imulq   $56, %rax, %rax
    addq    %r14, %rax             # rax -> cell j base (rho field)

    movsd   -56+8(%rax), %xmm0     # vx(j-1)
    movsd   56+8(%rax), %xmm1      # vx(j+1)
    comisd  %xmm0, %xmm1           # compare vx(j+1) vs vx(j-1)
    jb      .Lneed_compute
    movsd   .Lone(%rip), %xmm0
    ret

.Lneed_compute:
    movsd   -112+32(%rax), %xmm1   # p(j-2)
    movsd   -56+32(%rax), %xmm2    # p(j-1)
    movsd   56+32(%rax), %xmm3     # p(j+1)
    movsd   112+32(%rax), %xmm4    # p(j+2)
    movsd   32(%rax), %xmm5        # p(j)
    movsd   40(%rax), %xmm6        # gamma(j)

    # d = |p(j+1) - p(j-1)|
    movsd   %xmm3, %xmm0
    subsd   %xmm2, %xmm0
    andpd   .Labsmask(%rip), %xmm0 # xmm0 = d

    # denom = |p(j+2) - p(j-2)|, clamp to >= 1e-99
    movsd   %xmm4, %xmm7
    subsd   %xmm1, %xmm7
    andpd   .Labsmask(%rip), %xmm7 # xmm7 = raw denom
    movsd   .Lminbeta(%rip), %xmm1
    maxsd   %xmm1, %xmm7           # xmm7 = denom clamped

    # beta = d / denom
    movsd   %xmm0, %xmm1
    divsd   %xmm7, %xmm1           # xmm1 = beta

    # z = d / (gamma(j) * p(j))
    movsd   %xmm6, %xmm2
    mulsd   %xmm5, %xmm2           # gamma*p
    movsd   %xmm0, %xmm3
    divsd   %xmm2, %xmm3           # xmm3 = z

    # t1 = (0.85 - beta) * 10.0 , clamp to [0,1]
    movsd   .Lc85(%rip), %xmm4
    subsd   %xmm1, %xmm4
    mulsd   .Linvhi(%rip), %xmm4   # xmm4 = (0.85-beta)/(0.1)
    movsd   .Lzero(%rip), %xmm5
    maxsd   %xmm5, %xmm4
    movsd   .Lone(%rip), %xmm6
    minsd   %xmm6, %xmm4           # xmm4 = t1 clamped [0,1]

    # t2 = (0.75 - z) * 2.0, cap at 1 (no lower clamp mentioned, but natural min is fine; only "capped at 1")
    movsd   .Lc75(%rip), %xmm2
    subsd   %xmm3, %xmm2
    mulsd   .Linvlo(%rip), %xmm2   # xmm2 = (0.75-z)/0.5
    minsd   %xmm6, %xmm2           # cap at 1 (xmm6 = 1.0)

    # value = max(t1, t2)
    maxsd   %xmm2, %xmm4
    movapd  %xmm4, %xmm0
    ret
