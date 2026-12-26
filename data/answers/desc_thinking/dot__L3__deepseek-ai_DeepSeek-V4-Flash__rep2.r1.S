.globl dot
.type dot, @function

dot:
    # x86-64 System V: rdi = n, rsi = x, rdx = y
    # Returns xmm0 = sum

    xor     %eax, %eax          # i = 0
    vxorpd  %xmm0, %xmm0, %xmm0 # sum = 0.0

    # Check if we have at least 4 elements for vectorized path
    cmp     $4, %rdi
    jl      .Lscalar_loop       # small n use scalar (rcx=0 already)

    # Prepare for AVX2 loop
    mov     %rdi, %r8           # copy n
    shr     $2, %r8             # r8 = n / 4
    shl     $4, %r8             # r8 = (n/4)*16 bytes (4 doubles per iteration)

    xor     %ecx, %ecx          # byte offset for vector loop

.Lvector_loop:
    vmovupd (%rsi,%rcx), %ymm1   # load x[i..i+3]
    vmovupd (%rdx,%rcx), %ymm2   # load y[i..i+3]
    vmulpd  %ymm2, %ymm1, %ymm3  # multiply element-wise
    vaddpd  %ymm3, %ymm0, %ymm0  # accumulate into sum
    add     $32, %rcx            # advance 32 bytes (4 doubles)
    cmp     %r8, %rcx
    jne     .Lvector_loop

    # Horizontal add of ymm0 to get total sum
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0   # xmm0 = low + high (2 doubles)
    vhaddpd %xmm0, %xmm0, %xmm0   # horizontal sum -> (low+high, low+high)
    # xmm0[0] now contains the total sum of the vectorized part

    # Process remaining elements (0 to 3)
    mov     %rdi, %r9
    shr     $2, %r9
    shl     $2, %r9               # r9 = (n/4)*4 (elements covered by vector loop)
    test    %r9, %r9
    jz      .Ldone                # if no remainder (n divisible by 4)

    mov     %r9, %rcx             # start index for scalar loop
.Lscalar_loop:
    movsd   (%rsi,%rcx,8), %xmm1  # load x[i]
    movsd   (%rdx,%rcx,8), %xmm2  # load y[i]
    mulsd   %xmm2, %xmm1          # multiply
    addsd   %xmm1, %xmm0          # add to sum
    inc     %rcx
    cmp     %rdi, %rcx
    jl      .Lscalar_loop
    jmp     .Ldone

.Ldone:
    vzeroupper          # clear upper ymm state before returning
    ret
.size dot, .-dot
