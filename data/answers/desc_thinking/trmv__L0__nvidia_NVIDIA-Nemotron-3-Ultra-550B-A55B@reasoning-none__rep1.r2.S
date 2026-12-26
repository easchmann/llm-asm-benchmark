.text
.globl trmv
.type trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
# RDI = n, RSI = L, RDX = x, RCX = y
trmv:
    testq %rdi, %rdi
    jle .Lreturn

    xorq %rax, %rax                 # i = 0

.Louter_loop:
    # Save i (rax) before using it for address calculation
    movq %rax, %r10

    vxorpd %ymm0, %ymm0, %ymm0      # sum vector = 0
    xorq %r8, %r8                   # j = 0

    # Calculate row base address: L + i * n * 8
    imulq %rdi, %r10, %r9           # r9 = i * n
    leaq (%rsi,%r9,8), %r9          # r9 = &L[i*n]

.Linner_loop:
    # Check if we can do 4 elements (AVX2) and stay within j <= i
    leaq 4(%r8), %r11
    cmpq %rax, %r11
    ja .Linner_scalar_loop

    # Vectorized load: 4 doubles from L and 4 from x
    vmovupd (%r9,%r8,8), %ymm1      # L[i*n + j .. j+3]
    vmovupd (%rdx,%r8,8), %ymm2     # x[j .. j+3]
    vmulpd %ymm2, %ymm1, %ymm1      # L * x
    vaddpd %ymm1, %ymm0, %ymm0      # sum += L*x
    addq $4, %r8
    jmp .Linner_loop

.Linner_scalar_loop:
    cmpq %rax, %r8
    ja .Lhorizontal_add
    vmovsd (%r9,%r8,8), %xmm1       # L[i*n + j]
    vmulsd (%rdx,%r8,8), %xmm1, %xmm1 # L * x[j]
    vaddsd %xmm1, %xmm0, %xmm0      # sum += L*x (low element)
    addq $1, %r8
    jmp .Linner_scalar_loop

.Lhorizontal_add:
    # Sum the 4 elements in ymm0
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits
    vaddpd %xmm1, %xmm0, %xmm0      # add high to low
    vhaddpd %xmm0, %xmm0, %xmm0     # horizontal add: [a+b, c+d]
    vhaddpd %xmm0, %xmm0, %xmm0     # horizontal add: [a+b+c+d, ...]
    vmovsd %xmm0, (%rcx,%rax,8)     # y[i] = sum

    addq $1, %rax
    cmpq %rdi, %rax
    jl .Louter_loop

.Lreturn:
    ret

.size trmv, .-trmv
