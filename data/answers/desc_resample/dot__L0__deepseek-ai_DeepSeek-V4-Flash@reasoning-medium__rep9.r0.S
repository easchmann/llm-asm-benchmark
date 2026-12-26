    .text
    .globl dot
    .type dot, @function
dot:
    # rdi = n, rsi = x, rdx = y

    # If n < 4, process all elements scalar
    cmp     $4, %rdi
    jl      .Lscalar_all

    # Vectorised loop: process 4 doubles per iteration using AVX2/FMA
    vpxor   %ymm0, %ymm0, %ymm0        # vector accumulator = 0.0
    mov     %rdi, %r8
    shr     $2, %r8                    # r8 = n / 4 (number of vector iterations)
    xor     %ecx, %ecx                 # loop counter i = 0
    xor     %r10d, %r10d               # element offset = 0
.Lvec_loop:
    vmovupd (%rsi, %r10, 8), %ymm1     # load 4 doubles from x
    vmovupd (%rdx, %r10, 8), %ymm2     # load 4 doubles from y
    vfmadd231pd %ymm1, %ymm2, %ymm0    # ymm0 += ymm1 * ymm2
    add     $4, %r10
    inc     %rcx
    cmp     %r8, %rcx
    jl      .Lvec_loop

    # Reduce vector ymm0 to a scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1      # high 128 bits
    vaddpd  %xmm0, %xmm1, %xmm0        # low + high
    vhaddpd %xmm0, %xmm0, %xmm0        # horizontal sum of two lanes

    # Process remaining elements (n % 4)
    mov     %rdi, %r9
    sub     %r10, %r9                  # remainder = n - processed
    test    %r9, %r9
    jle     .Ldone

    mov     %r10, %r11                 # start index for remainder
.Lscalar_rem:
    movsd   (%rsi, %r11, 8), %xmm1
    movsd   (%rdx, %r11, 8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %r11
    dec     %r9
    jnz     .Lscalar_rem
    jmp     .Ldone

.Lscalar_all:
    # n < 4: simple scalar loop
    xorps   %xmm0, %xmm0
    xor     %r11, %r11
.Lscalar_all_loop:
    movsd   (%rsi, %r11, 8), %xmm1
    movsd   (%rdx, %r11, 8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %r11
    dec     %rdi
    jnz     .Lscalar_all_loop

.Ldone:
    vzeroupper
    ret
    .size dot, .-dot
