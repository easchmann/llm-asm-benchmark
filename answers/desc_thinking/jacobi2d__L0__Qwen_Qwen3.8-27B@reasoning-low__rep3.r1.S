    .section .rodata
    .align 32
.Lconst_0_2:
    .double 0.2, 0.2, 0.2, 0.2

    .text
    .globl jacobi2d
    .type jacobi2d, @function
    .size jacobi2d, . - jacobi2d

jacobi2d:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rdx, %r12          # r12 = A
    mov    %rcx, %r13          # r13 = B
    mov    %rdi, %r15          # r15 = tsteps
    mov    %rsi, %rbp          # rbp = n
    lea    (, %rsi, 8), %r14  # r14 = n*8 (row stride in bytes)

    mov    %rbp, %rbx
    sub    $2, %rbx            # rbx = n-2 (interior count per row)

    vmovapd .Lconst_0_2(%rip), %ymm0

    dec    %r15
    jz     .Ldone

.Louter:
    # ===== Sweep 1: A -> B =====
    lea    8(%r12), %r8              # r8  = &A[0][1]
    lea    8(%r12, %r14), %r9       # r9  = &A[1][1]
    lea    8(%r12, %r14, 2), %r10   # r10 = &A[2][1]
    lea    8(%r13, %r14), %r11      # r11 = &B[1][1]

    mov    %rbx, %rax
.Ls1_rows:
    mov    %rbx, %rcx
    shr    $2, %rcx              # vec_count = (n-2)/4
    mov    %rbx, %rdx
    and    $3, %rdx              # rem_count = (n-2)%4

    test   %rcx, %rcx
    jz     .Ls1_scalar
.Ls1_vec:
    vmovupd (%r9), %ymm1
    vmovupd -8(%r9), %ymm2
    vmovupd 8(%r9), %ymm3
    vmovupd (%r8), %ymm4
    vmovupd (%r10), %ymm5
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vaddpd %ymm4, %ymm1, %ymm1
    vaddpd %ymm5, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r11)
    add    $32, %r8
    add    $32, %r9
    add    $32, %r10
    add    $32, %r11
    dec    %rcx
    jnz    .Ls1_vec
.Ls1_scalar:
    vzeroupper
    test   %rdx, %rdx
    jz     .Ls1_advance
.Ls1_scalar_loop:
    movsd  (%r9), %xmm1
    addsd  -8(%r9), %xmm1
    addsd  8(%r9), %xmm1
    addsd  (%r8), %xmm1
    addsd  (%r10), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  %xmm1, (%r11)
    add    $8, %r8
    add    $8, %r9
    add    $8, %r10
    add    $8, %r11
    dec    %rdx
    jnz    .Ls1_scalar_loop
.Ls1_advance:
    mov    %rbx, %rdx
    sal    $3, %rdx              # rdx = (n-2)*8
    sub    %rdx, %r9             # r9  = center row start
    sub    %rdx, %r10            # r10 = down row start
    sub    %rdx, %r11            # r11 = dest row start
    mov    %r9, %r8              # new up = old center
    mov    %r10, %r9             # new center = old down
    add    %r14, %r10            # new down = old down + stride
    add    %r14, %r11            # new dest = old dest + stride
    dec    %rax
    jnz    .Ls1_rows

    # ===== Sweep 2: B -> A =====
    lea    8(%r13), %r8              # r8  = &B[0][1]
    lea    8(%r13, %r14), %r9       # r9  = &B[1][1]
    lea    8(%r13, %r14, 2), %r10   # r10 = &B[2][1]
    lea    8(%r12, %r14), %r11      # r11 = &A[1][1]

    mov    %rbx, %rax
.Ls2_rows:
    mov    %rbx, %rcx
    shr    $2, %rcx
    mov    %rbx, %rdx
    and    $3, %rdx

    test   %rcx, %rcx
    jz     .Ls2_scalar
.Ls2_vec:
    vmovupd (%r9), %ymm1
    vmovupd -8(%r9), %ymm2
    vmovupd 8(%r9), %ymm3
    vmovupd (%r8), %ymm4
    vmovupd (%r10), %ymm5
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vaddpd %ymm4, %ymm1, %ymm1
    vaddpd %ymm5, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r11)
    add    $32, %r8
    add    $32, %r9
    add    $32, %r10
    add    $32, %r11
    dec    %rcx
    jnz    .Ls2_vec
.Ls2_scalar:
    vzeroupper
    test   %rdx, %rdx
    jz     .Ls2_advance
.Ls2_scalar_loop:
    movsd  (%r9), %xmm1
    addsd  -8(%r9), %xmm1
    addsd  8(%r9), %xmm1
    addsd  (%r8), %xmm1
    addsd  (%r10), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  %xmm1, (%r11)
    add    $8, %r8
    add    $8, %r9
    add    $8, %r10
    add    $8, %r11
    dec    %rdx
    jnz    .Ls2_scalar_loop
.Ls2_advance:
    mov    %rbx, %rdx
    sal    $3, %rdx
    sub    %rdx, %r9
    sub    %rdx, %r10
    sub    %rdx, %r11
    mov    %r9, %r8
    mov    %r10, %r9
    add    %r14, %r10
    add    %r14, %r11
    dec    %rax
    jnz    .Ls2_rows

    dec    %r15
    jnz    .Louter

.Ldone:
    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret
