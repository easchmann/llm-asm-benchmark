.text
.globl nrm2
.type nrm2, @function
nrm2:
    # rdi = n, rsi = x
    xorpd      %xmm0, %xmm0        # scalar accumulator for tail (and final if n<4)
    vxorpd     %ymm1, %ymm1, %ymm1 # vector accumulator (4 partial sums)
    xor        %rcx, %rcx          # loop index
    mov        %rdi, %rax          # rax = n

    cmp        $4, %rax
    jl         .Ltail

    mov        %rax, %rdx
    and        $-4, %rdx           # rdx = n rounded down to multiple of 4

.Lvec_loop:
    cmp        %rdx, %rcx
    jge        .Lreduce
    vmovupd    (%rsi,%rcx,8), %ymm2
    vmulpd     %ymm2, %ymm2, %ymm2
    vaddpd     %ymm2, %ymm1, %ymm1
    add        $4, %rcx
    jmp        .Lvec_loop

.Lreduce:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd     %xmm2, %xmm1, %xmm1   # xmm1 = [e0+e2, e1+e3]
    vhaddpd    %xmm1, %xmm1, %xmm1   # xmm1[0] = total vector sum
    movapd     %xmm1, %xmm0

.Ltail:
    cmp        %rax, %rcx
    jge        .Ldone
    movsd      (%rsi,%rcx,8), %xmm2
    mulsd      %xmm2, %xmm2
    addsd      %xmm2, %xmm0
    inc        %rcx
    jmp        .Ltail

.Ldone:
    sqrtsd     %xmm0, %xmm0
    vzeroupper
    ret

.size nrm2, .-nrm2
