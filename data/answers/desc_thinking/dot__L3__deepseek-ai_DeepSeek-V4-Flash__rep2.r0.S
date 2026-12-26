.globl dot
.type dot, @function

dot:
    # x86-64 System V: rdi = n, rsi = x, rdx = y
    # Returns xmm0 = sum

    test    %rdi, %rdi
    jle     .Lreturn_zero       # if n <= 0 return 0.0 (though n>=1 guaranteed)

    xor     %eax, %eax          # i = 0
    vxorpd  %xmm0, %xmm0, %xmm0 # sum = 0.0

    # Check if we have at least 4 elements for vectorized path (if n < 4 scalar tail)
    cmp     $4, %rdi
    jl      .Lscalar_loop       # small n use scalar

    # Prepare for 4-way unrolled AVX2 loop
    xor     %ecx, %ecx          # vector index offset

    # Because n runtime, we process n/4 full vectors and then scalar remainder
    mov     %rdi, %r8           # copy n
    shr     $2, %r8             # r8 = n / 4 (count of 4-element chunks)
    shl     $2, %r8             # r8 = (n/4)*4  -> elements covered by vector loop
    test    %r8, %r8
    jz      .Lvector_done       # if no full vectors, skip

    # Main AVX2 loop: process 4 doubles per iteration
.Lvector_loop:
    vmovupd (%rsi,%rcx,8), %ymm1   # load x[i..i+3]
    vmovupd (%rdx,%rcx,8), %ymm2   # load y[i..i+3]
    vmulpd  %ymm2, %ymm1, %ymm3   # multiply element-wise
    vaddpd  %ymm3, %ymm0, %ymm0   # accumulate into sum
    add     $4, %rcx              # advance 4 elements
    cmp     %r8, %rcx
    jne     .Lvector_loop

    # Horizontal add of ymm0 into xmm0 (sum of 4 lanes -> lower xmm)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0   # xmm0 = low + high (2 doubles)
    vhaddpd %xmm0, %xmm0, %xmm0   # horizontal sum -> (low + high, low + high)
    # now xmm0[0] contains total sum for the vectorized part

    # Now process remaining elements (0 to 3) scalar
    # n_rem = n - r8
    mov     %rdi, %r9
    sub     %r8, %r9              # remaining count
    test    %r9, %r9
    jz      .Ldone                # no remainder

    # Use r8 as starting index for scalar loop
    mov     %r8, %rcx             # index = r8
.Lscalar_loop:
    movsd   (%rsi,%rcx,8), %xmm1  # load x[i]
    movsd   (%rdx,%rcx,8), %xmm2  # load y[i]
    mulsd   %xmm2, %xmm1          # multiply
    addsd   %xmm1, %xmm0          # add to sum
    inc     %rcx
    cmp     %rdi, %rcx
    jl      .Lscalar_loop
    jmp     .Ldone

.Lvector_done:
    # for n < 4 but still positive, go scalar
    # already set eax=0, sum=0
    xor     %rcx, %rcx
    jmp     .Lscalar_loop

.Lreturn_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret

.Ldone:
    vzeroupper          # clear upper ymm state before returning
    ret
.size dot, .-dot
