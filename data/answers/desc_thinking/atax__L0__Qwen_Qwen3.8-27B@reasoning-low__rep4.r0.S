.globl atax
.text
.type atax, @function
.size atax, .-atax

atax:
    push %rbp
    push %rbx
    push %r10
    push %r11
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12      # r12 = m
    mov %rsi, %r13      # r13 = n
    mov %rdx, %r14      # r14 = A (current row pointer)
    mov %rcx, %r15      # r15 = x
    mov %r8, %rbx       # rbx = y
    mov %r9, %r10       # r10 = tmp

    # Row stride in bytes
    mov %r13, %r11
    shl $3, %r11         # r11 = n * 8

    # === Zero y[0..n-1] ===
    mov %rbx, %rcx       # rcx = running pointer
    mov %r13, %rax
    shr $3, %rax         # rax = n/8
    mov %r13, %r8
    and $7, %r8          # r8 = n%8
    vxorps %ymm0, %ymm0, %ymm0

.Lzero_main:
    vmovups %ymm0, (%rcx)
    vmovups %ymm0, 32(%rcx)
    add $64, %rcx
    dec %rax
    jnz .Lzero_main

.Lzero_tail:
    vmovsd %xmm0, (%rcx)
    add $8, %rcx
    dec %r8
    jnz .Lzero_tail

    # === Outer loop: for i = 0 to m-1 ===
.Louter:
    # --- Dot product: dot = sum_{j=0}^{n-1} A[i,j] * x[j] ---
    mov %r14, %r9        # r9 = A row pointer
    mov %r15, %rcx       # rcx = x pointer
    mov %r13, %rax
    shr $2, %rax         # rax = n/4
    mov %r13, %r8
    and $3, %r8          # r8 = n%4

    vxorps %xmm0, %xmm0, %xmm0
    vxorps %xmm1, %xmm1, %xmm1

.Ldot4:
    movupd (%r9), %xmm2
    movupd (%rcx), %xmm3
    vmulpd %xmm3, %xmm2, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0

    movupd 16(%r9), %xmm2
    movupd 16(%rcx), %xmm3
    vmulpd %xmm3, %xmm2, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1

    add $32, %r9
    add $32, %rcx
    dec %rax
    jnz .Ldot4

    # Reduce two 128-bit accumulators to scalar
    vaddpd %xmm1, %xmm0, %xmm0    # xmm0 = [s0, s1]
    movhpd %xmm0, %xmm1           # xmm1[0:63] = s1
    vaddsd %xmm1, %xmm0, %xmm0    # xmm0[0:63] = s0 + s1

.Ldot_tail:
    movsd (%r9), %xmm2
    movsd (%rcx), %xmm3
    vmulpd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    add $8, %r9
    add $8, %rcx
    dec %r8
    jnz .Ldot_tail

    # Store tmp[i] = dot
    movsd %xmm0, (%r10)

    # --- y[j] += A[i,j] * dot for all j ---
    # Broadcast dot to 256-bit register
    vshufpd $0, %xmm0, %xmm0, %xmm1     # xmm1 = [dot, dot, dot, dot]
    vinsertf128 $1, %xmm1, %xmm1, %ymm2  # ymm2 = broadcast(dot)

    mov %r14, %r9        # r9 = A row pointer (reset)
    mov %rbx, %rcx       # rcx = y pointer
    mov %r13, %rax
    shr $2, %rax         # rax = n/4
    mov %r13, %r8
    and $3, %r8          # r8 = n%4

.Lscale4:
    vmovupd (%r9), %ymm3
    vmovupd (%rcx), %ymm4
    vmulpd %ymm2, %ymm3, %ymm3     # ymm3 = A_chunk * dot
    vaddpd %ymm3, %ymm4, %ymm4     # ymm4 = y_chunk + A_chunk * dot
    vmovupd %ymm4, (%rcx)
    add $32, %r9
    add $32, %rcx
    dec %rax
    jnz .Lscale4

.Lscale_tail:
    movsd (%r9), %xmm3
    movsd (%rcx), %xmm4
    vmulpd %xmm0, %xmm3, %xmm3     # xmm3[0:63] = A[j] * dot
    vaddsd %xmm3, %xmm4, %xmm4     # xmm4[0:63] = y[j] + A[j]*dot
    movsd %xmm4, (%rcx)
    add $8, %r9
    add $8, %rcx
    dec %r8
    jnz .Lscale_tail

    # Advance to next row
    add %r11, %r14
    add $8, %r10
    dec %r12
    jnz .Louter

    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %r11
    pop %r10
    pop %rbx
    pop %rbp
    ret
