.text
.globl heat3d
heat3d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    push %r8
    push %r9
    push %r10
    push %r11

    mov %rsi, %r12          # r12 = n
    lea -2(%r12), %r13      # r13 = n-2 (interior count)
    mov %rdi, %r14          # r14 = tsteps

    # Constants
    vmovsd .Lconst125(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm14
    vmovapd .Lminus2(%rip), %ymm13

    # Compute byte stride for i and j
    mov %r12, %rax
    imul %r12, %rax          # rax = n*n
    mov %rax, %r15           # r15 = n*n (elements)
    shl $3, %rax             # rax = 8*n*n (bytes per i slice)
    mov %rax, %rbp           # rbp = i_stride_bytes
    shl $3, %r15             # r15 = 8*n*n (bytes) 

    # Number of interior elements per row (k dimension)
    mov %r13, %r11           # r11 = n-2 interior count

    .Ltloop:
    # First sweep: B = f(A)
    # rdx = A, rcx = B
    mov %rdx, %r8            # r8 = A base
    mov %rcx, %r9            # r9 = B base

    xor %r10, %r10           # i = 0
.Li1:
    mov %r10, %rax
    imul %rbp, %rax          # i * i_stride_bytes

    xor %r11, %r11           # j = 0
.Lj1:
    mov %r11, %rsi
    imul %r12, %rsi
    shl $3, %rsi             # j * n * 8

    # Addresses:
    # A_center = r8 + rax + rsi
    # B_center = r9 + rax + rsi
    lea (%r8,%rax), %rdi
    lea (%r9,%rax), %rbx
    add %rsi, %rdi
    add %rsi, %rbx

    # Scalar loop over k (1 to n-2)
    xor %rdx, %rdx           # k = 0
.Lk1:
    lea (%rdi,%rdx,8), %rcx  # A[i][j][k]
    lea (%rbx,%rdx,8), %rsi  # B[i][j][k]

    # Load center and neighbors
    vmovsd -8(%rcx), %xmm0   # A[i][j][k-1]
    vmovsd 8(%rcx), %xmm1    # A[i][j][k+1]
    vmovsd (%rcx), %xmm2     # A[i][j][k]

    # A[i-1][j][k] address: r8 + (i-1)*stride + j*n*8 + k*8
    mov %r10, %rax
    dec %rax
    imul %rbp, %rax
    add %rsi, %rax           # + j*n*8 + k*8
    lea (%r8,%rax), %rax
    vmovsd (%rax), %xmm3     # A[i-1][j][k]

    # A[i+1][j][k] address: r8 + (i+1)*stride + j*n*8 + k*8
    mov %r10, %rax
    inc %rax
    imul %rbp, %rax
    add %rsi, %rax
    lea (%r8,%rax), %rax
    vmovsd (%rax), %xmm4     # A[i+1][j][k]

    # A[i][j+1][k] = A + i*stride + (j+1)*n*8 + k*8
    mov %r11, %rax
    inc %rax
    imul %r12, %rax
    shl $3, %rax
    add %r10, %rax
    imul %rbp, %rax
    add %rdx, %rax
    shl $3, %rax
    lea (%r8,%rax), %rax
    vmovsd 8(%rax), %xmm5   # A[i][j+1][k] (note: j+1 offset)

    # A[i][j-1][k] = A + i*stride + (j-1)*n*8 + k*8
    mov %r11, %rax
    dec %rax
    imul %r12, %rax
    shl $3, %rax
    add %r10, %rax
    imul %rbp, %rax
    add %rdx, %rax
    shl $3, %rax
    lea (%r8,%rax), %rax
    vmovsd -8(%rax), %xmm6  # A[i][j-1][k]

    # Combine: sum_neighbors = (A[i+1]+A[i-1]) + (A[j+1]+A[j-1]) + (A[k+1]+A[k-1])
    vaddsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm5, %xmm3, %xmm3
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm0, %xmm3, %xmm3

    # -2*A[i][j][k] (× -2)
    vmovsd .Lminus2_scalar(%rip), %xmm7
    vmulsd %xmm2, %xmm7, %xmm7
    vaddsd %xmm7, %xmm3, %xmm3

    # × 0.125
    vmovsd .Lconst125_scalar(%rip), %xmm7
    vmulsd %xmm7, %xmm3, %xmm3

    # + A[i][j][k]
    vaddsd %xmm2, %xmm3, %xmm3

    # Store to B
    vmovsd %xmm3, (%rsi)

    inc %rdx
    cmp %r13, %rdx
    jl .Lk1

    inc %r11
    cmp %r13, %r11
    jl .Lj1

    inc %r10
    cmp %r13, %r10
    jl .Li1

    # Second sweep: A = f(B) — swap A and B
    mov %rdx, %r8            # rdx still has last k value, so save correct base
    mov %rcx, %r9            # r9 = original B base
    mov %r8, %r10            # r10 = original A base (but will be overwritten)
    mov %r9, %r8             # r8 = B base (source)
    mov %r10, %r9            # r9 = A base (dest)

    xor %r10, %r10           # i = 0 (reuse)
.Li2:
    mov %r10, %rax
    imul %rbp, %rax

    xor %r11, %r11           # j = 0
.Lj2:
    mov %r11, %rsi
    imul %r12, %rsi
    shl $3, %rsi

    lea (%r8,%rax), %rdi     # source (B)
    lea (%r9,%rax), %rbx     # dest (A)
    add %rsi, %rdi
    add %rsi, %rbx

    xor %rdx, %rdx           # k = 0
.Lk2:
    lea (%rdi,%rdx,8), %rcx  # B[i][j][k]
    lea (%rbx,%rdx,8), %rsi  # A[i][j][k]

    vmovsd -8(%rcx), %xmm0   # B[i][j][k-1]
    vmovsd 8(%rcx), %xmm1    # B[i][j][k+1]
    vmovsd (%rcx), %xmm2     # B[i][j][k]

    # B[i-1][j][k]
    mov %r10, %rax
    dec %rax
    imul %rbp, %rax
    add %rsi, %rax
    lea (%r8,%rax), %rax
    vmovsd (%rax), %xmm3

    # B[i+1][j][k]
    mov %r10, %rax
    inc %rax
    imul %rbp, %rax
    add %rsi, %rax
    lea (%r8,%rax), %rax
    vmovsd (%rax), %xmm4

    # B[i][j+1][k]
    mov %r11, %rax
    inc %rax
    imul %r12, %rax
    shl $3, %rax
    add %r10, %rax
    imul %rbp, %rax
    add %rdx, %rax
    shl $3, %rax
    lea (%r8,%rax), %rax
    vmovsd 8(%rax), %xmm5

    # B[i][j-1][k]
    mov %r11, %rax
    dec %rax
    imul %r12, %rax
    shl $3, %rax
    add %r10, %rax
    imul %rbp, %rax
    add %rdx, %rax
    shl $3, %rax
    lea (%r8,%rax), %rax
    vmovsd -8(%rax), %xmm6

    vaddsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm5, %xmm3, %xmm3
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm0, %xmm3, %xmm3

    vmovsd .Lminus2_scalar(%rip), %xmm7
    vmulsd %xmm2, %xmm7, %xmm7
    vaddsd %xmm7, %xmm3, %xmm3

    vmovsd .Lconst125_scalar(%rip), %xmm7
    vmulsd %xmm7, %xmm3, %xmm3

    vaddsd %xmm2, %xmm3, %xmm3

    vmovsd %xmm3, (%rsi)

    inc %rdx
    cmp %r13, %rdx
    jl .Lk2

    inc %r11
    cmp %r13, %r11
    jl .Lj2

    inc %r10
    cmp %r13, %r10
    jl .Li2

    dec %r14
    jnz .Ltloop

    pop %r11
    pop %r10
    pop %r9
    pop %r8
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.section .rodata
.align 8
.Lconst125: .double 0.125
.Lminus2:   .double -2.0
.Lconst125_scalar: .double 0.125
.Lminus2_scalar:   .double -2.0
