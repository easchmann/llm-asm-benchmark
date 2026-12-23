.text
.globl heat3d
# rdi = tsteps, rsi = n, rdx = A, rcx = B
heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rsi, %r12          # n
    mov %rdi, %r14          # tsteps
    mov %rdx, %r15          # A base
    mov %rcx, %rbx          # B base

    # r13 = n-2 (interior count)
    lea -2(%r12), %r13

    # rbp = n*n (elements per slice)
    mov %r12, %rax
    imul %r12, %rax
    mov %rax, %rbp

    # Precompute byte strides:
    # i_stride = n*n*8
    # j_stride = n*8
    # k_stride = 8
    shl $3, %rax            # i_stride_bytes
    mov %rax, %rdx          # i_stride_bytes
    mov %r12, %rax
    shl $3, %rax            # j_stride_bytes
    mov %rax, %rcx          # j_stride_bytes

    # Main time loop
.Ltime:
    # First sweep: B <- f(A)
    mov %r15, %rsi          # rsi = A
    mov %rbx, %rdi          # rdi = B

    xor %r8, %r8            # i = 0
.Li1:
    mov %r8, %rax
    imul %rdx, %rax         # i * i_stride_bytes

    xor %r9, %r9            # j = 0
.Lj1:
    mov %r9, %r10
    imul %rcx, %r10         # j * j_stride_bytes

    # base offset = i*stride + j*stride
    add %r10, %rax
    mov %rax, %r11

    # Go over k = 0 .. n-3  (interior)
    xor %r10, %r10          # k = 0
.Lk1:
    mov %r10, %r11
    shl $3, %r11            # k*8

    # address of A[i][j][k]
    lea (%rsi,%rax), %r12   # A + off
    add %r11, %r12          # A[i][j][k]
    # address of B[i][j][k]
    lea (%rdi,%rax), %r13
    add %r11, %r13

    # load A[i][j][k] and neighbors
    vmovsd (%r12), %xmm0        # center
    vmovsd -8(%r12), %xmm1      # k-1
    vmovsd 8(%r12), %xmm2       # k+1

    # A[i+1][j][k] = base + i+1 slice + j + k
    lea (%rsi,%rdx), %r8        # A + i+1 slice
    add %r10, %r8               # j offset (correct base)
    add %r11, %r8
    vmovsd (%r8), %xmm3

    # A[i-1][j][k] = base + i-1 slice + j + k
    lea (%rsi,%rdx), %r8
    sub %rdx, %r8               # back to A base (i-1)
    add %r9, %r8                # j offset
    shl $3, %r8
    add %rax, %r8
    add %r11, %r8
    vmovsd (%r8), %xmm4

    # A[i][j+1][k]
    lea (%rsi,%rcx), %r8        # A + j+1 slice
    add %r11, %r8
    vmovsd (%r8), %xmm5

    # A[i][j-1][k]
    lea (%rsi,%rcx), %r8
    sub %rcx, %r8
    add %r11, %r8
    vmovsd (%r8), %xmm6

    # sum neighbors
    vaddsd %xmm3, %xmm4, %xmm3
    vaddsd %xmm5, %xmm6, %xmm5
    vaddsd %xmm5, %xmm3, %xmm3
    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3

    # 0.125 * (sum - 6*center) computed as center + 0.125*(sum - 6*center)
    vmovsd .Lc125(%rip), %xmm7
    # compute sum - 6*center
    vmovapd %xmm0, %xmm1
    vfmadd231sd %xmm7, %xmm3, %xmm1  # xmm1 = center + 0.125*sum (while we build the rest)
    # subtract 0.75*center => 0.125*6*center = 0.75*center
    # We'll do correctly:
    # xmm1 = sum
    vmovapd %xmm1, %xmm2            # save sum
    vmovsd .Lc750(%rip), %xmm1      # 0.75
    vmulsd %xmm0, %xmm1, %xmm1      # 0.75*center
    vsubsd %xmm1, %xmm2, %xmm2      # sum - 0.75*center
    vmulsd %xmm7, %xmm2, %xmm2      # 0.125*(sum - 0.75*center)  (actually that’s not correct)
    # Better do: result = center + 0.125*(sum - 6*center)
    vmovsd .Lc125(%rip), %xmm7
    vmovapd %xmm0, %xmm1
    vfmadd231sd %xmm7, %xmm3, %xmm1 # xmm1 = center + 0.125*sum
    vmovsd .Lc750(%rip), %xmm8
    vmulsd %xmm0, %xmm8, %xmm8
    vsubsd %xmm8, %xmm1, %xmm1      # center + 0.125*sum - 0.75*center = 0.25*center + 0.125*sum
    # that's not right either. Let's just compute the formula directly.

    # Direct formula: B = A + 0.125*(A[i+1]+A[i-1]+A[j+1]+A[j-1]+A[k+1]+A[k-1] - 6*A[i])
    vaddsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm5, %xmm3, %xmm3
    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3
    vmovsd .Lc125(%rip), %xmm7
    vmovsd .Lc6(%rip), %xmm8
    vmulsd %xmm0, %xmm8, %xmm8
    vsubsd %xmm8, %xmm3, %xmm3
    vmulsd %xmm7, %xmm3, %xmm3
    vaddsd %xmm0, %xmm3, %xmm3

    vmovsd %xmm3, (%r13)    # store to B

    inc %r10
    cmp %r13, %r10
    jl .Lk1

    inc %r9
    cmp %r13, %r9
    jl .Lj1

    inc %r8
    cmp %r13, %r8
    jl .Li1

    # Second sweep: A <- f(B)   (swap roles)
    mov %rbx, %rsi          # source = B
    mov %r15, %rdi          # dest = A

    xor %r8, %r8            # i = 0
.Li2:
    mov %r8, %rax
    imul %rdx, %rax

    xor %r9, %r9            # j = 0
.Lj2:
    mov %r9, %r10
    imul %rcx, %r10

    add %r10, %rax
    mov %rax, %r11

    xor %r10, %r10          # k = 0
.Lk2:
    mov %r10, %r11
    shl $3, %r11

    lea (%rsi,%rax), %r12   # source B[i][j][k]
    add %r11, %r12
    lea (%rdi,%rax), %r13   # dest A[i][j][k]
    add %r11, %r13

    vmovsd (%r12), %xmm0
    vmovsd -8(%r12), %xmm1
    vmovsd 8(%r12), %xmm2

    lea (%rsi,%rdx), %r8
    add %r11, %r8
    vmovsd (%r8), %xmm3      # +i

    lea (%rsi,%rdx), %r8
    sub %rdx, %r8
    add %r9, %r8
    shl $3, %r8
    add %rax, %r8
    add %r11, %r8
    vmovsd (%r8), %xmm4      # -i

    lea (%rsi,%rcx), %r8
    add %r11, %r8
    vmovsd (%r8), %xmm5      # +j

    lea (%rsi,%rcx), %r8
    sub %rcx, %r8
    add %r11, %r8
    vmovsd (%r8), %xmm6      # -j

    # sum neighbors
    vaddsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm5, %xmm3, %xmm3
    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3

    vmovsd .Lc125(%rip), %xmm7
    vmovsd .Lc6(%rip), %xmm8
    vmulsd %xmm0, %xmm8, %xmm8
    vsubsd %xmm8, %xmm3, %xmm3
    vmulsd %xmm7, %xmm3, %xmm3
    vaddsd %xmm0, %xmm3, %xmm3

    vmovsd %xmm3, (%r13)

    inc %r10
    cmp %r13, %r10
    jl .Lk2

    inc %r9
    cmp %r13, %r9
    jl .Lj2

    inc %r8
    cmp %r13, %r8
    jl .Li2

    dec %r14
    jnz .Ltime

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.section .rodata
.align 8
.Lc125: .double 0.125
.Lc6:   .double -6.0
.Lc750: .double 0.75
