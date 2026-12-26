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
    vxorpd %ymm0, %ymm0, %ymm0      # sum vector = 0
    movq %rax, %r8                  # j = 0
    leaq (%rsi,%rax,8), %r9         # L_i = &L[i*n] (base of current row)
    leaq (%rsi,%rax,8), %r10        # row_ptr = &L[i*n] (will multiply by n)

    # We need L[i*n + j]. Address is L + (i*n + j)*8.
    # We have i in RAX. We can maintain row_base = L + i*n*8.
    # Inside inner loop, element address = row_base + j*8.
    # x address = RDX + j*8.

.Linner_loop:
    # Check if we can do 4 elements (AVX2)
    leaq 4(%r8), %r11
    cmpq %rdi, %r11
    ja .Linner_scalar_loop

    # Vectorized load: 4 doubles from L and 4 from x
    vmovupd (%r9,%r8,8), %ymm1      # L[i*n + j .. j+3]
    vmovupd (%rdx,%r8,8), %ymm2     # x[j .. j+3]
    vmulpd %ymm2, %ymm1, %ymm1      # L * x
    vaddpd %ymm1, %ymm0, %ymm0      # sum += L*x
    addq $4, %r8
    jmp .Linner_loop

.Linner_scalar_loop:
    cmpq %rdi, %r8
    jae .Lhorizontal_add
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
