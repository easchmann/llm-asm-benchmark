.section .text
.globl dot
.type dot, @function
dot:
    # rdi = n (long), rsi = x (const double*), rdx = y (const double*)
    # Return value in xmm0

    # Clear vector accumulator (4 doubles)
    vxorpd  %ymm0, %ymm0, %ymm0

    # Compute vector loop limit: n & -4 (largest multiple of 4 <= n)
    mov     %rdi, %rax
    and     $-4, %rax          # rax = n & ~3

    # Element index i in rcx, start at 0
    xor     %rcx, %rcx

.Lvector_loop:
    cmp     %rax, %rcx
    jge     .Lvector_done

    # Load 4 doubles from x[i]
    vmovupd (%rsi,%rcx,8), %ymm1
    # Multiply by 4 doubles from y[i]
    vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1
    # Accumulate
    vaddpd  %ymm1, %ymm0, %ymm0

    add     $4, %rcx
    jmp     .Lvector_loop

.Lvector_done:
    # Horizontal reduction of ymm0 to scalar in xmm0
    # xmm0 holds low 128 bits of ymm0
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = high 128 bits
    vaddpd       %xmm1, %xmm0, %xmm0 # xmm0 = low + high -> [s0+s2, s1+s3]
    vhaddpd      %xmm0, %xmm0, %xmm0 # xmm0[0] = (s0+s2)+(s1+s3), xmm0[1] = same

    # Scalar cleanup loop for remaining n % 4 elements
.Lscalar_loop:
    cmp     %rdi, %rcx
    jge     .Ldone

    movsd   (%rsi,%rcx,8), %xmm1
    mulsd   (%rdx,%rcx,8), %xmm1
    addsd   %xmm1, %xmm0

    inc     %rcx
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

.size dot, .-dot
