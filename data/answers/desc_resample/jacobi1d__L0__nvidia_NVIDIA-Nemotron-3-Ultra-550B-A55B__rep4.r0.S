.section .rodata
.align 32
inv3:
    .double 0.33333333333333331483   # 1.0/3.0

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Load constant 1/3 into ymm15 (broadcast to all lanes)
    vbroadcastsd inv3(%rip), %ymm15

    # Save arguments in caller-saved registers
    mov %rdi, %r8          # tsteps
    mov %rsi, %r9          # n
    mov %rdx, %r10         # A
    mov %rcx, %r11         # B

    test %r8, %r8
    jle .Lend

.Louter:
    # ---------------------------------------------------------
    # First inner loop: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    # ---------------------------------------------------------
    # Vectorized part (process 4 doubles per iteration)
    mov $1, %rax                   # i = 1
    mov %r9, %rdi
    sub $5, %rdi                   # rdi = n-5 (last i for vector loop)
    cmp %rax, %rdi
    jl .Lscalar1_start             # if n-5 < 1, skip vector loop

.Lvec1:
    vmovupd -8(%r10,%rax,8), %ymm0     # A[i-1 .. i+2]
    vmovupd (%r10,%rax,8), %ymm1       # A[i   .. i+3]
    vmovupd 8(%r10,%rax,8), %ymm2      # A[i+1 .. i+4]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0        # multiply by 1/3
    vmovupd %ymm0, (%r11,%rax,8)       # store to B[i .. i+3]
    add $4, %rax
    cmp %rax, %rdi
    jge .Lvec1                         # continue while i <= n-5

.Lscalar1_start:
    # Scalar remainder
    mov %r9, %rdi
    sub $2, %rdi                   # rdi = n-2 (last interior index)
    cmp %rax, %rdi
    jl .Lfirst_done                # if current i > n-2, skip

.Lscalar1:
    vmovsd -8(%r10,%rax,8), %xmm0      # A[i-1]
    vaddsd (%r10,%rax,8), %xmm0, %xmm0 # + A[i]
    vaddsd 8(%r10,%rax,8), %xmm0, %xmm0# + A[i+1]
    vmulsd %xmm15, %xmm0, %xmm0        # * 1/3
    vmovsd %xmm0, (%r11,%rax,8)        # B[i]
    inc %rax
    cmp %rax, %rdi
    jge .Lscalar1                      # continue while i <= n-2

.Lfirst_done:
    # ---------------------------------------------------------
    # Second inner loop: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    # ---------------------------------------------------------
    # Vectorized part
    mov $1, %rax
    mov %r9, %rdi
    sub $5, %rdi
    cmp %rax, %rdi
    jl .Lscalar2_start

.Lvec2:
    vmovupd -8(%r11,%rax,8), %ymm0     # B[i-1 .. i+2]
    vmovupd (%r11,%rax,8), %ymm1       # B[i   .. i+3]
    vmovupd 8(%r11,%rax,8), %ymm2      # B[i+1 .. i+4]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rax,8)       # store to A[i .. i+3]
    add $4, %rax
    cmp %rax, %rdi
    jge .Lvec2

.Lscalar2_start:
    mov %r9, %rdi
    sub $2, %rdi
    cmp %rax, %rdi
    jl .Lsecond_done

.Lscalar2:
    vmovsd -8(%r11,%rax,8), %xmm0
    vaddsd (%r11,%rax,8), %xmm0, %xmm0
    vaddsd 8(%r11,%rax,8), %xmm0, %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%r10,%rax,8)
    inc %rax
    cmp %rax, %rdi
    jge .Lscalar2

.Lsecond_done:
    dec %r8
    jnz .Louter

.Lend:
    vzeroupper
    ret

.size jacobi1d, .-jacobi1d
