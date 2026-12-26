.text
.globl trmm
.type trmm, @function
.size trmm, .-trmm

trmm:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rdi, %r12         # r12 = m
    mov    %rsi, %r13         # r13 = n
    mov    %rdx, %r14         # r14 = A
    mov    %rcx, %r15         # r15 = B

    # Save alpha (arrives in xmm0)
    vmovsd %xmm0, %xmm15          # xmm15 = alpha (scalar)
    vbroadcastsd %xmm15, %ymm15   # ymm15 = alpha in all 4 lanes

    # Compute strides in bytes
    mov    %r13, %r10
    shl    $3, %r10               # r10 = 8*n
    mov    %r12, %r11
    shl    $3, %r11               # r11 = 8*m

    # Tail length: n % 4
    mov    %r13, %rbx
    and    $3, %rbx               # rbx = n % 4

    xor    %eax, %eax
.Li_loop:
    # r8 = &B[i*n]
    mov    %rax, %rdx
    imul   %r13, %rdx
    lea    (%r15, %rdx, 8), %r8

    # rcx = n_vec = n - (n%4)
    mov    %r13, %rcx
    sub    %rbx, %rcx

    xor    %r9d, %r9d
.Lcol_loop:
    # Load B[i*n + col .. col+3]
    vmovupd %ymm0, (%r8, %r9, 8)

    # rdi = &A[(i+1)*m + i]
    lea    1(%rax), %rdi
    imul   %r12, %rdi
    add    %rax, %rdi
    lea    (%r14, %rdi, 8), %rdi

    # rsi = &B[(i+1)*n + col]
    lea    1(%rax), %rsi
    imul   %r13, %rsi
    add    %r9, %rsi
    lea    (%r15, %rsi, 8), %rsi

    # rdx = k-loop counter = m - 1 - i
    mov    %r12, %rdx
    sub    %rax, %rdx
    dec    %rdx

.Lk_loop:
    test   %rdx, %rdx
    jle    .Lk_done
    vmovsd     %xmm1, (%rdi)
    vbroadcastsd %xmm1, %ymm1
    vmovupd    %ymm2, (%rsi)
    vmulpd     %ymm2, %ymm1, %ymm1
    vaddpd     %ymm1, %ymm0, %ymm0
    add    %r11, %rdi
    add    %r10, %rsi
    dec    %rdx
    jmp    .Lk_loop
.Lk_done:
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r8, %r9, 8)

    add    $4, %r9d
    cmp    %rcx, %r9
    jb     .Lcol_loop

    # --- Tail: handle remaining (n % 4) scalar elements ---
    test   %rbx, %rbx
    je     .Lnext_i

    mov    %r13, %rcx
    sub    %rbx, %rcx             # rcx = n_vec
    lea    (%r8, %rcx, 8), %r9   # r9 = &B[i*n + n_vec]

    xor    %edx, %edx
.Ltail_loop:
    cmp    %rbx, %rdx
    jge    .Lnext_i

    # Load B[i*n + n_vec + j]
    vmovsd %xmm0, (%r9, %rdx, 8)

    # rdi = &A[(i+1)*m + i]
    lea    1(%rax), %rdi
    imul   %r12, %rdi
    add    %rax, %rdi
    lea    (%r14, %rdi, 8), %rdi

    # rsi = &B[(i+1)*n + n_vec]
    lea    1(%rax), %rsi
    imul   %r13, %rsi
    add    %rcx, %rsi
    lea    (%r15, %rsi, 8), %rsi

    # rcx = k-loop counter
    mov    %r12, %rcx
    sub    %rax, %rcx
    dec    %rcx

.Ltail_k:
    test   %rcx, %rcx
    jle    .Ltail_k_done
    vmovsd %xmm1, (%rdi)
    vmovsd %xmm2, (%rsi, %rdx, 8)
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add    %r11, %rdi
    add    %r10, %rsi
    dec    %rcx
    jmp    .Ltail_k
.Ltail_k_done:
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%r9, %rdx, 8)

    inc    %rdx
    jmp    .Ltail_loop
.Lnext_i:
    inc    %rax
    cmp    %r12, %rax
    jb     .Li_loop

    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

.section .note.GNU-stack,"",@progbits
