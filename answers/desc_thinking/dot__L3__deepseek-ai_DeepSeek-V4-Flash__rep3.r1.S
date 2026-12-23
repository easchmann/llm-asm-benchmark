# dot_product.S
# double dot(long n, const double *x, const double *y)

    .text
    .globl  dot
dot:
    # System V: rdi = n, rsi = x, rdx = y
    xorpd   %xmm0, %xmm0            # sum = 0.0

    # Handle vectorization for n >= 8 (AVX2, 4 doubles per vector)
    cmp     $8, %rdi
    jl      .Lscalar_start

    # ---- Vectorized portion for n >= 8 ----
    mov     %rdi, %rax              # copy n
    and     $~3, %rax               # number of elements to process in chunks of 4
    xor     %ecx, %ecx              # index offset = 0

.Lvector_loop:
    vmovupd (%rsi,%rcx,8), %ymm1   # load 4 doubles from x
    vmovupd (%rdx,%rcx,8), %ymm2   # load 4 doubles from y
    vfmadd231pd %ymm2, %ymm1, %ymm0 # ymm0 += x*y (4 doubles)
    add     $4, %rcx                # move to next 4 elements
    cmp     %rax, %rcx
    jl      .Lvector_loop

    # Reduce partial sum from ymm0 to scalar
    vextractf128 $1, %ymm0, %xmm1    # high 128 bits
    addpd   %xmm1, %xmm0             # low + high
    movhlps %xmm0, %xmm1             # high 64 bits of low
    addsd   %xmm1, %xmm0             # sum now in xmm0[0]

    # Handle remaining elements (0 to 3)
    mov     %rax, %rcx               # start index for scalar remainder
    jmp     .Lscalar_check

.Lscalar_start:
    xor     %ecx, %ecx              # start at index 0

.Lscalar_check:
    cmp     %rdi, %rcx
    jge     .Ldone

.Lscalar_loop:
    movsd   (%rsi,%rcx,8), %xmm1
    mulsd   (%rdx,%rcx,8), %xmm1
    addsd   %xmm1, %xmm0
    inc     %rcx
    cmp     %rdi, %rcx
    jl      .Lscalar_loop

.Ldone:
    vzeroupper                      # clean up AVX state
    ret
