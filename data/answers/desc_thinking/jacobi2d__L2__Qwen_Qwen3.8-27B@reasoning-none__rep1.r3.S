    .file   "jacobi2d.s"
    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

    .p2align 4
jacobi2d:
    # %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    mov     %rsp, %rbp

    mov     %rdi, %r12      # tsteps
    mov     %rsi, %r13      # n
    mov     %rdx, %r14      # A
    mov     %rcx, %r15      # B

    test    %r12, %r12
    jle     .Lend

.Lstep_loop:
    # Pass 1: Compute B from A
    # B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
    mov     $1, %r11        # i = 1
    mov     %r13, %r8
    dec     %r8             # r8 = n - 1

.Lrow1:
    cmp     %r8, %r11
    jge     .Lrow1_done

    mov     $1, %r10        # j = 1
    mov     %r11, %rax
    imul    %r13, %rax      # rax = i * n
    mov     %r15, %rbx      # B pointer
    mov     %r14, %rcx      # A pointer

.Lcol1:
    cmp     %r8, %r10
    jge     .Lcol1_done

    # Compute offset for A[i][j]
    mov     %rax, %r9
    add     %r10, %r9       # r9 = i*n + j

    # Load the 5 values from A
    movsd   (%rcx, %r9, 8), %xmm0       # A[i][j]
    movsd   -8(%rcx, %r9, 8), %xmm1     # A[i][j-1]
    movsd   8(%rcx, %r9, 8), %xmm2      # A[i][j+1]

    # A[i+1][j] = A[(i+1)*n + j] = A[i*n + n + j]
    lea     (%rax, %r13, 1), %r11
    add     %r10, %r11
    movsd   (%rcx, %r11, 8), %xmm3

    # A[i-1][j] = A[(i-1)*n + j] = A[i*n - n + j]
    sub     %r13, %r9
    movsd   (%rcx, %r9, 8), %xmm4

    # Sum them up
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0

    # Multiply by 0.2
    movsd   .LC0(%rip), %xmm1
    mulsd   %xmm1, %xmm0

    # Store to B[i][j]
    mov     %rax, %r9
    add     %r10, %r9
    movsd   %xmm0, (%rbx, %r9, 8)

    inc     %r10
    jmp     .Lcol1

.Lcol1_done:
    inc     %r11
    jmp     .Lrow1

.Lrow1_done:
    # Pass 2: Compute A from B
    # A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
    mov     $1, %r11        # i = 1
    mov     %r13, %r8
    dec     %r8             # r8 = n - 1

.Lrow2:
    cmp     %r8, %r11
    jge     .Lrow2_done

    mov     $1, %r10        # j = 1
    mov     %r11, %rax
    imul    %r13, %rax      # rax = i * n
    mov     %r14, %rbx      # A pointer (output)
    mov     %r15, %rcx      # B pointer (input)

.Lcol2:
    cmp     %r8, %r10
    jge     .Lcol2_done

    # Compute offset for B[i][j]
    mov     %rax, %r9
    add     %r10, %r9       # r9 = i*n + j

    # Load the 5 values from B
    movsd   (%rcx, %r9, 8), %xmm0       # B[i][j]
    movsd   -8(%rcx, %r9, 8), %xmm1     # B[i][j-1]
    movsd   8(%rcx, %r9, 8), %xmm2      # B[i][j+1]

    # B[i+1][j] = B[(i+1)*n + j]
    lea     (%rax, %r13, 1), %r11
    add     %r10, %r11
    movsd   (%rcx, %r11, 8), %xmm3

    # B[i-1][j] = B[(i-1)*n + j]
    sub     %r13, %r9
    movsd   (%rcx, %r9, 8), %xmm4

    # Sum them up
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0

    # Multiply by 0.2
    movsd   .LC0(%rip), %xmm1
    mulsd   %xmm1, %xmm0

    # Store to A[i][j]
    mov     %rax, %r9
    add     %r10, %r9
    movsd   %xmm0, (%rbx, %r9, 8)

    inc     %r10
    jmp     .Lcol2

.Lcol2_done:
    inc     %r11
    jmp     .Lrow2

.Lrow2_done:
    dec     %r12
    jg      .Lstep_loop

.Lend:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .section .rodata
.LC0:
    .double 0.2
    .section .text
