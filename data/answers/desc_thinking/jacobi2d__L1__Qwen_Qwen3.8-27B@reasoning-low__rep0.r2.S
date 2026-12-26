.globl jacobi2d
.type jacobi2d, @function
.text

jacobi2d:
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rdi, %r12          # r12 = tsteps
    mov    %rsi, %r13          # r13 = n
    mov    %rdx, %r14          # r14 = A
    mov    %rcx, %r15          # r15 = B

    # row stride in bytes
    mov    %r13, %rbx
    shl    $3, %rbx            # rbx = n * 8

    # load 0.2 constant into ymm0 as [0.2, 0.2, 0.2, 0.2]
    movabs $0x3FC999999999999A, %rax
    vmovq  %rax, %xmm7         # xmm7 = [0.2, 0]
    vmovddup %xmm7, %xmm7      # xmm7 = [0.2, 0.2]
    vmovdqa %xmm7, %xmm0       # lower 128 bits of ymm0 = [0.2, 0.2]
    vinsertf128 $1, %xmm7, %ymm0, %ymm0  # ymm0 = [0.2, 0.2, 0.2, 0.2]

.Louter:
    dec    %r12
    jz     .Ldone

    # --- Half step 1: A -> B ---
    mov    %r14, %rdx          # src = A
    mov    %r15, %rsi          # dst = B
    jmp    .Linner

    # --- Half step 2: B -> A ---
    mov    %r15, %rdx          # src = B
    mov    %r14, %rsi          # dst = A

.Linner:
    # rdx = source base, rsi = dest base
    mov    $1, %rax            # i = 1

.Lrow:
    # Compute row pointers
    mov    %rax, %rcx
    imul   %rbx, %rcx          # rcx = i * stride
    lea    (%rdx, %rcx, 1), %r8   # r8  = &src[i][0]
    lea    (%rsi, %rcx, 1), %r9   # r9  = &dst[i][0]
    mov    %r8, %rdi
    sub    %rbx, %rdi          # rdi = &src[i-1][0]
    mov    %r8, %r10
    add    %rbx, %r10          # r10 = &src[i+1][0]

    # Set column offset to first interior column (column 1, byte offset 8)
    mov    $8, %rcx

    # Vector loop: process 4 columns at a time
    mov    %r13, %r11
    sub    $2, %r11
    shr    $2, %r11            # r11 = (n-2)/4
    jz     .Lscalar_start

.Lvec:
    vmovupd (%rdi, %rcx, 1),   %ymm1      # src[i-1][j..j+3]
    vmovupd -8(%r8, %rcx, 1),  %ymm2      # src[i][j-1..j+2]
    vmovupd (%r8, %rcx, 1),    %ymm3      # src[i][j..j+3]
    vmovupd 8(%r8, %rcx, 1),   %ymm4      # src[i][j+1..j+4]
    vmovupd (%r10, %rcx, 1),   %ymm5      # src[i+1][j..j+3]
    vaddpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm3, %ymm4, %ymm2
    vaddpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm5, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r9, %rcx, 1)
    add    $32, %rcx
    dec    %r11
    jnz    .Lvec

.Lscalar_start:
    # Scalar remainder: (n-2) % 4 elements
    mov    %r13, %r11
    sub    $2, %r11
    and    $3, %r11            # r11 = (n-2) % 4
    jz     .Lrow_next

.Lscalar:
    vmovsd (%rdi, %rcx, 1),   %xmm1      # src[i-1][j]
    vmovsd -8(%r8, %rcx, 1),  %xmm2      # src[i][j-1]
    vmovsd (%r8, %rcx, 1),    %xmm3      # src[i][j]
    vmovsd 8(%r8, %rcx, 1),   %xmm4      # src[i][j+1]
    vmovsd (%r10, %rcx, 1),   %xmm5      # src[i+1][j]
    vaddsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm3, %xmm4, %xmm2
    vaddsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm5, %xmm1, %xmm1
    vmulsd %xmm7, %xmm1, %xmm1
    vmovsd %xmm1, (%r9, %rcx, 1)
    add    $8, %rcx
    dec    %r11
    jnz    .Lscalar

.Lrow_next:
    inc    %rax
    lea    -2(%r13), %r11
    cmp    %r11, %rax
    jle    .Lrow

    # End of current half-step, go to next
    jmp    .Louter

.Ldone:
    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

.size jacobi2d, .-jacobi2d
