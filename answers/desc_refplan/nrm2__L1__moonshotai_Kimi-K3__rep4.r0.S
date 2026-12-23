    .text
    .globl  nrm2
    .type   nrm2, @function

# double nrm2(long n, const double *x)
#   rdi = n, rsi = x
#   returns sqrt(sum_{i<n} x[i]^2) in xmm0
nrm2:
    movq    %rdi, %rax
    andq    $-4, %rax               # rax = n & -4  (end of vector part)
    xorl    %ecx, %ecx              # rcx = i = 0
    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator = 0

    # --- vector loop: 4 doubles per iteration ---
.Lvec:
    cmpq    %rax, %rcx
    jge     .Lreduce
    vmovupd (%rsi,%rcx,8), %ymm1    # load x[i..i+3] (unaligned ok)
    vmulpd  %ymm1, %ymm1, %ymm1     # square each lane
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate
    addq    $4, %rcx
    jmp     .Lvec

    # --- horizontal reduction: 4 lanes -> lane 0 of xmm0 ---
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0     # fold high pair into low pair
    vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1 = lane 1
    vaddsd  %xmm1, %xmm0, %xmm0     # xmm0 = total of vector part

    # --- scalar tail loop ---
.Ltail:
    cmpq    %rdi, %rcx
    jge     .Ldone
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .Ltail

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0     # sqrt(s)
    vzeroupper
    ret

    .size   nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
