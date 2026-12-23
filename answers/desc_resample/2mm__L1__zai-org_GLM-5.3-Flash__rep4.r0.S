# mm2 -- 2mm style kernel:
#   tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
#   D[i][j]   = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
# GNU assembler, AT&T syntax, System V ABI.

    .text
    .globl mm2
    .type mm2, @function

# Stack frame layout relative to %rbp:
#   rbp+8   return address
#   rbp+16  B
#   rbp+24  C
#   rbp+32  D
#   rbp-48  ni
#   rbp-56  nj
#   rbp-64  nk
#   rbp-72  nl
#   rbp-88  B
#   rbp-96  C
#   rbp-104 D
#   rbp-112 tmp

mm2:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $128, %rsp

    # save integer arguments
    mov  %rdi, -48(%rbp)        # ni
    mov  %rsi, -56(%rbp)        # nj
    mov  %rdx, -64(%rbp)        # nk
    mov  %rcx, -72(%rbp)        # nl
    mov  16(%rbp), %rax
    mov  %rax, -88(%rbp)        # B
    mov  24(%rbp), %rax
    mov  %rax, -96(%rbp)        # C
    mov  32(%rbp), %rax
    mov  %rax, -104(%rbp)       # D
    mov  %r8,  -112(%rbp)       # tmp

    # alpha -> ymm7, beta -> ymm8 (broadcast low double)
    vmovddup %xmm0, %ymm7
    vmovddup %xmm1, %ymm8

# ================= Phase 1: tmp = alpha * A * B =================
    mov  -48(%rbp), %r12        # loop counter over i
    mov  -112(%rbp), %r10       # current tmp row pointer
    mov  %r9, %r13              # current A row pointer
.Li1:
    mov  %r10, %r14             # tmp row base for this i
    mov  %r13, %r15             # A row base for this i
    mov  -64(%rbp), %rsi
    shl  $3, %rsi               # A row stride in bytes (nk*8)
    mov  -56(%rbp), %rdx
    shl  $3, %rdx               # nj*8 (B row stride / tmp row stride)
    mov  -56(%rbp), %rdi
    and  $-4, %rdi
    shl  $3, %rdi               # byte limit of the 4-wide vector part
    xor  %ebx, %ebx             # byte offset within the row

.Ljv1:                          # vector part: 4 columns of tmp at a time
    vxorpd %ymm0, %ymm0, %ymm0  # accumulator (sum over k)
    mov  -88(%rbp), %rax        # B
    mov  -64(%rbp), %rcx        # nk
    mov  %rdx, %r8
    imul %rcx, %r8
    sub  %rdx, %r8
    add  %r8, %rax              # point at B row (nk-1)
.Lk1:
    vbroadcastsd -8(%r15,%rcx,8), %ymm1   # A[i][k]
    vmovupd (%rax,%rbx), %ymm2            # B[k][j..j+3]
    vfmadd231pd %ymm2, %ymm1, %ymm0
    sub  %rdx, %rax             # previous B row
    dec  %rcx
    jnz  .Lk1
    vmulpd %ymm7, %ymm0, %ymm0  # multiply by alpha
    vmovupd %ymm0, (%r14,%rbx)
    add  $32, %rbx
    cmp  %rdi, %rbx
    jb   .Ljv1

    # scalar tail for the remaining (nj % 4) columns
    mov  %rdi, %r11
    cmp  %rdx, %r11
    jae  .Ltd1
.Ljt1:
    vxorpd %xmm0, %xmm0, %xmm0
    mov  -88(%rbp), %rax
    mov  -64(%rbp), %rcx
    mov  %rdx, %r8
    imul %rcx, %r8
    sub  %rdx, %r8
    add  %r8, %rax              # B row (nk-1)
    add  %r11, %rax             # .. at column j
.Lkt1:
    vmovsd (%rax), %xmm2                  # B[k][j]
    vmovsd -8(%r15,%rcx,8), %xmm3         # A[i][k]
    vfmadd231sd %xmm3, %xmm2, %xmm0
    sub  %rdx, %rax
    dec  %rcx
    jnz  .Lkt1
    vmulsd %xmm7, %xmm0, %xmm0
    vmovsd %xmm0, (%r14,%r11)
    add  $8, %r11
    cmp  %rdx, %r11
    jb   .Ljt1
.Ltd1:
    add  %rsi, %r13             # advance A row pointer
    add  %rdx, %r10             # advance tmp row pointer
    dec  %r12
    jnz  .Li1

# ================= Phase 2: D = beta*D + tmp*C =================
    mov  -48(%rbp), %r12
    mov  -112(%rbp), %r10       # current tmp row pointer
    mov  -104(%rbp), %rbx       # current D row pointer
.Li2:
    mov  %r10, %r14             # tmp row base for this i
    mov  %rbx, %r15             # D row base for this i
    mov  -72(%rbp), %rdx
    shl  $3, %rdx               # nl*8 (C row stride / D row stride)
    mov  -72(%rbp), %rdi
    and  $-4, %rdi
    shl  $3, %rdi               # byte limit of the 4-wide vector part
    xor  %r11d, %r11d           # byte offset within the row

.Ljv2:                          # vector part: 4 columns of D at a time
    vxorpd %ymm0, %ymm0, %ymm0  # accumulator (sum over k)
    mov  -56(%rbp), %rcx        # nj
    mov  -96(%rbp), %rax        # C
    mov  %rdx, %r8
    imul %rcx, %r8
    sub  %rdx, %r8
    add  %r8, %rax              # point at C row (nj-1)
.Lk2:
    vbroadcastsd -8(%r14,%rcx,8), %ymm1   # tmp[i][k]
    vmovupd (%rax,%r11), %ymm2            # C[k][j..j+3]
    vfmadd231pd %ymm2, %ymm1, %ymm0
    sub  %rdx, %rax             # previous C row
    dec  %rcx
    jnz  .Lk2
    vmovupd (%r15,%r11), %ymm2            # D[i][j..j+3]
    vfmadd231pd %ymm2, %ymm8, %ymm0       # acc += beta * D
    vmovupd %ymm0, (%r15,%r11)
    add  $32, %r11
    cmp  %rdi, %r11
    jb   .Ljv2

    # scalar tail for the remaining (nl % 4) columns
    mov  %rdi, %rsi
    cmp  %rdx, %rsi
    jae  .Ltd2
.Ljt2:
    vxorpd %xmm0, %xmm0, %xmm0
    mov  -56(%rbp), %rcx
    mov  -96(%rbp), %rax
    mov  %rdx, %r8
    imul %rcx, %r8
    sub  %rdx, %r8
    add  %r8, %rax              # C row (nj-1)
    add  %rsi, %rax             # .. at column j
.Lkt2:
    vmovsd (%rax), %xmm2                  # C[k][j]
    vmovsd -8(%r14,%rcx,8), %xmm3         # tmp[i][k]
    vfmadd231sd %xmm3, %xmm2, %xmm0
    sub  %rdx, %rax
    dec  %rcx
    jnz  .Lkt2
    vmovsd (%r15,%rsi), %xmm2             # D[i][j]
    vmulsd %xmm8, %xmm2, %xmm2            # beta * D[i][j]
    vaddsd %xmm2, %xmm0, %xmm0
    vmovsd %xmm0, (%r15,%rsi)
    add  $8, %rsi
    cmp  %rdx, %rsi
    jb   .Ljt2
.Ltd2:
    mov  -56(%rbp), %rsi
    shl  $3, %rsi               # nj*8
    add  %rsi, %r10             # advance tmp row pointer
    add  %rdx, %rbx             # advance D row pointer
    dec  %r12
    jnz  .Li2

    add  $128, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret

    .size mm2, .-mm2
