    .text
    .globl trmm
    .type  trmm, @function

trmm:
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    push   %r11
    sub    $8, %rsp

    # Save arguments
    mov    %rdi, %rbx       # rbx = m
    mov    %rsi, %r14       # r14 = n
    mov    %rcx, %r12       # r12 = A
    mov    %r8,  %r13       # r13 = B

    # ymm0 = alpha (broadcast)
    vmovsd %rdx, %xmm0
    vbroadcastsd %xmm0, %ymm0

    # If m <= 0, return (though problem says m >= 1)
    cmp    $0, %rbx
    jle    .Ldone

    # i starts at m-1
    mov    %rbx, %r15
    dec    %r15

.Louter_i:
    # r15 = i (current row)
    xor    %r11, %r11      # r11 = j (column offset)

.Lj_loop:
    # Check how many columns remain
    mov    %r14, %rax
    sub    %r11, %rax
    cmp    $8, %rax
    jb     .Lremainder

    # Process 8 columns at a time
    vpxor  %ymm1, %ymm1, %ymm1   # acc0
    vpxor  %ymm2, %ymm2, %ymm2   # acc1

    # k from m-1 down to i
    mov    %rbx, %rcx
    dec    %rcx              # rcx = k, starts at m-1

.Lk_loop_8:
    # Compute address of A[k, i] = A + k*m + i
    mov    %rcx, %rax
    imul   %rbx, %rax        # rax = k * m
    add    %r15, %rax        # rax = k*m + i
    add    %r12, %rax        # rax = &A[k,i]
    vmovsd (%rax), %xmm3     # xmm3 = A[k,i]
    vbroadcastsd %xmm3, %ymm4 # ymm4 = A[k,i] broadcast

    # Compute address of B[k, j]
    mov    %rcx, %rax
    imul   %r14, %rax        # rax = k * n
    add    %r11, %rax        # rax = k*n + j
    add    %r13, %rax        # rax = &B[k, j]

    # Load B[k, j..j+3] and B[k, j+4..j+7]
    vmovupd (%rax), %ymm5     # ymm5 = B[k, j..j+3]
    vmovupd 32(%rax), %ymm6   # ymm6 = B[k, j+4..j+7]

    # If k == i, A[k,i] = 1 (diagonal), just add
    cmp    %r15, %rcx
    je     .Lk_loop_8_diag

    # Otherwise: acc += A[k,i] * B[k, :]
    vmulpd   %ymm4, %ymm5, %ymm5
    vaddpd   %ymm5, %ymm1, %ymm1
    vmulpd   %ymm4, %ymm6, %ymm6
    vaddpd   %ymm6, %ymm2, %ymm2
    jmp      .Lk_loop_8_next

.Lk_loop_8_diag:
    vaddpd   %ymm5, %ymm1, %ymm1
    vaddpd   %ymm6, %ymm2, %ymm2

.Lk_loop_8_next:
    dec    %rcx
    cmp    %r15, %rcx
    jge    .Lk_loop_8

    # Scale by alpha and store to B[i, j..j+7]
    vmulpd   %ymm0, %ymm1, %ymm1
    vmulpd   %ymm0, %ymm2, %ymm2

    # Address of B[i, j]
    mov    %r15, %rax
    imul   %r14, %rax        # rax = i * n
    add    %r11, %rax        # rax = i*n + j
    add    %r13, %rax        # rax = &B[i, j]
    vmovupd %ymm1, (%rax)
    vmovupd %ymm2, 32(%rax)

    # Next j chunk
    add    $8, %r11
    jmp    .Lj_loop

.Lremainder:
    # Handle remaining columns (1 to 7)
    # Process them one at a time using scalar doubles
    mov    %r11, %rdi       # rdi = current column c

.Lrem_col_loop:
    cmp    %r14, %rdi
    jge    .Lnext_i

    # For column c = rdi:
    # acc = 0
    xorpd  %xmm1, %xmm1     # xmm1 = accumulator

    # k from m-1 down to i
    mov    %rbx, %rcx
    dec    %rcx

.Lrem_k_loop:
    # Load A[k, i]
    mov    %rcx, %rax
    imul   %rbx, %rax        # rax = k * m
    add    %r15, %rax        # rax = k*m + i
    add    %r12, %rax        # rax = &A[k,i]
    vmovsd (%rax), %xmm2     # xmm2 = A[k,i]

    # Load B[k, c]
    mov    %rcx, %rax
    imul   %r14, %rax        # rax = k * n
    add    %rdi, %rax        # rax = k*n + c
    add    %r13, %rax        # rax = &B[k, c]
    vmovsd (%rax), %xmm3     # xmm3 = B[k, c]

    # If k == i, A[k,i] = 1
    cmp    %r15, %rcx
    je     .Lrem_k_diag

    # acc += A[k,i] * B[k,c]
    vmulpd   %xmm2, %xmm3, %xmm3
    vaddpd   %xmm3, %xmm1, %xmm1
    jmp      .Lrem_k_next

.Lrem_k_diag:
    vaddpd   %xmm3, %xmm1, %xmm1

.Lrem_k_next:
    dec    %rcx
    cmp    %r15, %rcx
    jge    .Lrem_k_loop

    # B[i, c] = alpha * acc
    vmulpd   %xmm0, %xmm1, %xmm1

    # Store to B[i, c]
    mov    %r15, %rax
    imul   %r14, %rax        # rax = i * n
    add    %rdi, %rax        # rax = i*n + c
    add    %r13, %rax        # rax = &B[i, c]
    vmovsd %xmm1, (%rax)

    # Next column
    inc    %rdi
    jmp    .Lrem_col_loop

.Lnext_i:
    # Decrement i and check if we're done
    dec    %r15
    cmp    $-1, %r15
    jge    .Louter_i

.Ldone:
    add    $8, %rsp
    pop    %r11
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

    .size trmm, .-trmm
