.section .text
.globl nrm2
.type nrm2, @function
nrm2:
    # rdi = n (number of elements, at least 1)
    # rsi = x (pointer to double array)
    # Returns Euclidean norm in xmm0

    mov    %rdi, %rax            # copy n
    and    $-4, %rax             # rax = n & -4 (largest multiple of 4 <= n)
    xor    %rcx, %rcx            # i = 0

    vxorpd %ymm0, %ymm0, %ymm0   # clear vector accumulator (4 lanes)

.Lvector_loop:
    cmp    %rax, %rcx
    jge    .Lvector_done

    vmovupd (%rsi, %rcx, 8), %ymm1    # load 4 doubles (unaligned)
    vmulpd  %ymm1, %ymm1, %ymm1       # square each element
    vaddpd  %ymm1, %ymm0, %ymm0       # accumulate
    add     $4, %rcx
    jmp     .Lvector_loop

.Lvector_done:
    # Reduce ymm0 (4 lanes) to xmm0 low lane
    vextractf128 $1, %ymm0, %xmm1     # upper 128 bits -> xmm1
    vaddpd       %xmm1, %xmm0, %xmm0  # add upper to lower (2 lanes)
    vhaddpd      %xmm0, %xmm0, %xmm0  # horizontal add: xmm0[0] += xmm0[1]

.Lscalar_loop:
    cmp    %rdi, %rcx
    jge    .Lscalar_done

    vmovsd (%rsi, %rcx, 8), %xmm1     # load one double
    vmulsd %xmm1, %xmm1, %xmm1        # square
    vaddsd %xmm1, %xmm0, %xmm0        # add to scalar accumulator (low 64 bits)
    inc    %rcx
    jmp    .Lscalar_loop

.Lscalar_done:
    vsqrtsd %xmm0, %xmm0, %xmm0       # square root of low double
    vzeroupper                        # clear upper YMM state
    ret

.size nrm2, .-nrm2
