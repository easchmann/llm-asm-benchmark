    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r15, rdi            # r15 = tsteps
    mov r12, rsi            # r12 = n
    mov r13, rdx            # r13 = A
    mov r14, rcx            # r14 = B

    # Compute strides (in bytes)
    lea r10, [rsi*8]        # r10 = n * 8        (j-stride)
    imul r11, r10, rsi      # r11 = n * n * 8    (i-stride)

    # Load floating-point constants
    movsd xmm6, [rip + .Lc_125]   # 0.125
    movsd xmm7, [rip + .Lc_25]    # 0.25

.Lt_loop:
    # ============ Pass 1: B[i,j,k] = f(A) ============
    xor rdx, rdx            # i_base_src = 0
    xor rcx, rcx            # i_base_dst = 0
    mov rbp, r12
    sub rbp, 2              # i_count = n - 2

.Li1:
    add rdx, r11            # i_base_src += n^2*8
    add rcx, r11            # i_base_dst += n^2*8
    lea rax, [rdx + r10 + 8]   # rax = &src[i,1,1]
    mov rsi, rax
    sub rsi, r11            # rsi = &src[i-1,1,1]
    mov rdi, rax
    sub rdi, r10            # rdi = &src[i,0,1]
    lea r8, [rcx + r10 + 8]    # r8  = &dst[i,1,1]

    mov rbx, r12
    sub rbx, 2              # j_count = n - 2

.Lj1:
    mov r9, r12
    sub r9, 2               # k_count = n - 2

.Lk1:
    # B[i,j,k] = 0.25*center + 0.125*(sum of 6 neighbors)
    movsd  xmm0, [rax]          # center = src[i,j,k]
    movsd  xmm1, [rax + r11]    # src[i+1,j,k]
    addsd  xmm1, [rsi]          # += src[i-1,j,k]
    addsd  xmm3, [rax + r10]    # src[i,j+1,k]
    addsd  xmm3, [rdi]          # += src[i,j-1,k]
    addsd  xmm5, [rax + 8]      # src[i,j,k+1]
    addsd  xmm5, [rax - 8]      # += src[i,j,k-1]
    addsd  xmm1, xmm3           # sum of 4 neighbors
    addsd  xmm1, xmm5           # sum of 6 neighbors
    mulsd  xmm1, xmm6           # 0.125 * sum6
    mulsd  xmm0, xmm7           # 0.25 * center
    addsd  xmm0, xmm1           # result
    movsd  [r8], xmm0           # dst[i,j,k] = result
    add    rax, 8
    add    r8, 8
    add    rsi, 8
    add    rdi, 8
    dec    r9
    jne    .Lk1

    # Advance to next j (k resets to 1)
    add rax, 16
    add r8, 16
    add rsi, 16
    add rdi, 16
    dec rbx
    jne .Lj1
    dec rbp
    jne .Li1

    # ============ Pass 2: A[i,j,k] = f(B) ============
    xor rdx, rdx            # i_base_src = 0 (now B)
    xor rcx, rcx            # i_base_dst = 0 (now A)
    mov rbp, r12
    sub rbp, 2

.Li2:
    add rdx, r11
    add rcx, r11
    lea rax, [rdx + r10 + 8]   # rax = &B[i,1,1]
    mov rsi, rax
    sub rsi, r11            # rsi = &B[i-1,1,1]
    mov rdi, rax
    sub rdi, r10            # rdi = &B[i,0,1]
    lea r8, [rcx + r10 + 8]    # r8  = &A[i,1,1]

    mov rbx, r12
    sub rbx, 2

.Lj2:
    mov r9, r12
    sub r9, 2

.Lk2:
    movsd  xmm0, [rax]
    movsd  xmm1, [rax + r11]
    addsd  xmm1, [rsi]
    addsd  xmm3, [rax + r10]
    addsd  xmm3, [rdi]
    addsd  xmm5, [rax + 8]
    addsd  xmm5, [rax - 8]
    addsd  xmm1, xmm3
    addsd  xmm1, xmm5
    mulsd  xmm1, xmm6
    mulsd  xmm0, xmm7
    addsd  xmm0, xmm1
    movsd  [r8], xmm0
    add    rax, 8
    add    r8, 8
    add    rsi, 8
    add    rdi, 8
    dec    r9
    jne    .Lk2

    add rax, 16
    add r8, 16
    add rsi, 16
    add rdi, 16
    dec rbx
    jne .Lj2
    dec rbp
    jne .Li2

    dec r15
    jne .Lt_loop

    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

    .section .rodata
    .align 8
.Lc_125:
    .double 0.125
.Lc_25:
    .double 0.25
