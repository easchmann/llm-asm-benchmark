.section .text
.globl dot
.type dot, @function
dot:
    # Arguments:
    #   rdi = n (long)
    #   rsi = x (const double *)
    #   rdx = y (const double *)
    # Return: xmm0 = dot product (double)

    movq    %rdi, %rcx            # rcx = n
    vxorpd  %ymm0, %ymm0, %ymm0   # acc0 = 0
    vxorpd  %ymm1, %ymm1, %ymm1   # acc1 = 0
    vxorpd  %ymm2, %ymm2, %ymm2   # acc2 = 0
    vxorpd  %ymm3, %ymm3, %ymm3   # acc3 = 0
    xorq    %rax, %rax            # rax = index i = 0

    # Vectorized loop: process 16 doubles (4 ymm registers) per iteration
    leaq    -16(%rcx), %r8        # r8 = n - 16
    jl      .Lreduce              # if n < 16, skip vector loop

.Lvector_loop:
    # Load 4 vectors from x (64 bytes)
    vmovupd (%rsi,%rax,8), %ymm4
    vmovupd 32(%rsi,%rax,8), %ymm5
    vmovupd 64(%rsi,%rax,8), %ymm6
    vmovupd 96(%rsi,%rax,8), %ymm7

    # Load 4 vectors from y
    vmovupd (%rdx,%rax,8), %ymm8
    vmovupd 32(%rdx,%rax,8), %ymm9
    vmovupd 64(%rdx,%rax,8), %ymm10
    vmovupd 96(%rdx,%rax,8), %ymm11

    # Fused Multiply-Add: acc += x * y
    # vfmadd132pd src1, src2, dest  -> dest = src1 * src2 + dest
    vfmadd132pd %ymm4, %ymm8, %ymm0
    vfmadd132pd %ymm5, %ymm9, %ymm1
    vfmadd132pd %ymm6, %ymm10, %ymm2
    vfmadd132pd %ymm7, %ymm11, %ymm3

    addq    $16, %rax             # i += 16
    cmpq    %rax, %r8
    jge     .Lvector_loop         # while (i <= n - 16)

.Lreduce:
    # Reduce 4 ymm accumulators (16 doubles) to single xmm0
    # Add high 128 bits to low 128 bits for each accumulator
    vextractf128 $1, %ymm0, %xmm4
    vaddpd       %xmm4, %xmm0, %xmm0
    vextractf128 $1, %ymm1, %xmm4
    vaddpd       %xmm4, %xmm1, %xmm1
    vextractf128 $1, %ymm2, %xmm4
    vaddpd       %xmm4, %xmm2, %xmm2
    vextractf128 $1, %ymm3, %xmm4
    vaddpd       %xmm4, %xmm3, %xmm3

    # Sum the 4 xmm accumulators
    vaddpd %xmm1, %xmm0, %xmm0
    vaddpd %xmm2, %xmm0, %xmm0
    vaddpd %xmm3, %xmm0, %xmm0

    # Horizontal add: xmm0 = [hi, lo] -> [hi+lo, hi+lo]
    vhaddpd %xmm0, %xmm0, %xmm0

.Lscalar:
    # Scalar cleanup for remaining elements (rax to n-1)
    cmpq    %rax, %rcx
    ja      .Lscalar_loop         # while (i < n) unsigned compare

    ret

.Lscalar_loop:
    movsd   (%rsi,%rax,8), %xmm1  # load x[i]
    mulsd   (%rdx,%rax,8), %xmm1  # x[i] * y[i]
    addsd   %xmm1, %xmm0          # acc += ...
    incq    %rax
    cmpq    %rax, %rcx
    ja      .Lscalar_loop

    ret

.size dot, .-dot
