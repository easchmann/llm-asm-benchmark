.globl nrm2
.text

nrm2:
    # n in rdi, x in rsi
    vxorpd %ymm0, %ymm0, %ymm0          # ymm0 = 0

    # Prepare vector loop count: rax = n & -4
    mov %rdi, %rax
    and $-4, %rax

    xor %rcx, %rcx                      # i = 0

    # Vector loop (4 elements per iteration)
.Lvector_loop:
    cmp %rax, %rcx
    jge .Lvector_done
    vmovupd (%rsi,%rcx,8), %ymm1        # load 4 doubles
    vmulpd %ymm1, %ymm1, %ymm1          # square
    vaddpd %ymm1, %ymm0, %ymm0          # accumulate
    add $4, %rcx
    jmp .Lvector_loop

.Lvector_done:
    # Reduce ymm0 to xmm0 (low 128 bits)
    vextractf128 $1, %ymm0, %xmm1       # upper 128 bits
    vaddpd %xmm1, %xmm0, %xmm0          # add into low 128

    # Reduce xmm0 from 2 to 1 lane
    vunpckhpd %xmm0, %xmm0, %xmm1       # get upper 64 bits
    vaddsd %xmm1, %xmm0, %xmm0          # add into low lane

    # Scalar tail loop: handle remaining elements
.Lscalar_loop:
    cmp %rdi, %rcx
    jge .Ldone
    movsd (%rsi,%rcx,8), %xmm1          # load one double
    vmulsd %xmm1, %xmm1, %xmm1           # square
    vaddsd %xmm1, %xmm0, %xmm0           # accumulate
    inc %rcx
    jmp .Lscalar_loop

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0         # sqrt of low lane
    vzeroupper
    ret
