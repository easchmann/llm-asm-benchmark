.text
.globl dot
.type dot, @function
dot:
    # double dot(long n, const double *x, const double *y)
    # RDI = n, RSI = x, RDX = y
    # Returns dot product in XMM0

    mov     %rdi, %rcx           # copy n to loop counter
    vxorpd  %ymm0, %ymm0, %ymm0  # zero vector accumulator (4 doubles)

.Lvector_loop:
    cmp     $4, %rcx
    jl      .Lvector_end         # exit if fewer than 4 elements remain

    vmovupd (%rsi), %ymm1        # load 4 doubles from x (unaligned)
    vmovupd (%rdx), %ymm2        # load 4 doubles from y
    vmulpd  %ymm2, %ymm1, %ymm1  # element-wise multiply
    vaddpd  %ymm1, %ymm0, %ymm0  # accumulate

    add     $32, %rsi            # advance x by 4*8 bytes
    add     $32, %rdx            # advance y by 4*8 bytes
    sub     $4, %rcx             # decrement element count
    jmp     .Lvector_loop

.Lvector_end:
    # Reduce YMM0 (4 partial sums) to a scalar in XMM0
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits (lanes 2,3) -> XMM1
    vaddpd  %xmm1, %xmm0, %xmm0     # add high and low 128 bits
    vhaddpd %xmm0, %xmm0, %xmm0     # horizontal add -> low 64 bits = total sum

    # Scalar remainder loop (0-3 elements)
    test    %rcx, %rcx
    jz      .Ldone

.Lscalar_loop:
    vmovsd  (%rsi), %xmm1          # load one double from x
    vmovsd  (%rdx), %xmm2          # load one double from y
    vmulsd  %xmm2, %xmm1, %xmm1    # multiply
    vaddsd  %xmm1, %xmm0, %xmm0    # accumulate

    add     $8, %rsi               # advance pointers by 8 bytes
    add     $8, %rdx
    dec     %rcx
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper                     # avoid AVX-SSE transition penalty
    ret
