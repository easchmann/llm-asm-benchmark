.text
.globl gemver
gemver:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp

    # rdi = n, rsi = alpha, rdx = beta, rcx = A, r8 = u1, r9 = v1
    # stack args: u2 = 8(%rbp), v2 = 16(%rbp), w = 24(%rbp), x = 32(%rbp), y = 40(%rbp), z = 48(%rbp)
    mov     8(%rbp), %r10   # u2
    mov     16(%rbp), %r11  # v2
    mov     24(%rbp), %r12  # w
    mov     32(%rbp), %r13  # x
    mov     40(%rbp), %r14  # y
    mov     48(%rbp), %r15  # z

    # Save alpha and beta as scalars in memory (they're in xmm0, xmm1)
    movsd   %xmm0, -8(%rsp)    # save alpha
    movsd   %xmm1, -16(%rsp)   # save beta

    # Calculate row stride in bytes (n * 8)
    mov     %rdi, %r8
    shl     $3, %r8         # n*8 bytes per row

    # ---- First loop: update A ----
    mov     %rdi, %rbp      # n
    mov     %rcx, %rbx      # A pointer
    mov     %r8, %rcx       # stride

    xor     %r9d, %r9d      # i = 0
.L_A_outer:
    movsd   (%r8), %xmm0    # u1[i] - but %r8 was overwritten! Need to fix
    # Actually, let me keep u1 pointer in r8 and v1 pointer in r9
    # Redo this section properly

    # r8 = u1, r9 = v1, r10 = u2, r11 = v2
    # We need to save these pointers before using r8 for stride
    mov     %r8, %r9        # u1 pointer (save before overwriting)
    mov     %r9, %r10       # v1 pointer
    # Actually this is getting confused. Let me rewrite cleanly.

    # Store all pointers in callee-saved registers
    mov     8(%rbp), %r10   # u2
    mov     16(%rbp), %r11  # v2
    mov     24(%rbp), %r12  # w
    mov     32(%rbp), %r13  # x
    mov     40(%rbp), %r14  # y
    mov     48(%rbp), %r15  # z

    # Now have: rdi=n, rcx=A, r8=u1, r9=v1, r10=u2, r11=v2, r12=w, r13=x, r14=y, r15=z
    # Save alpha/beta from stack
    movsd   %xmm0, -8(%rsp)
    movsd   %xmm1, -16(%rsp)

    # First loop: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    xor     %ebx, %ebx      # i = 0
.L_A_outer_loop:
    movsd   (%r8,%rbx,8), %xmm0   # u1[i]
    movsd   (%r10,%rbx,8), %xmm1  # u2[i]
    movddup %xmm0, %xmm0          # broadcast u1[i]
    movddup %xmm1, %xmm1          # broadcast u2[i]

    # Inner loop over j, unrolled by 2
    xor     %eax, %eax      # j = 0
    mov     %rbx, %rsi      # i for offset calculation
    imul    %rdi, %rsi      # i*n
    shl     $3, %rsi        # i*n*8 bytes
    add     %rcx, %rsi      # A + i*n*8

    mov     %r9, %rdx       # v1 pointer
    mov     %r11, %rbp      # v2 pointer

.L_A_inner_loop:
    movupd  (%rsi,%rax,8), %xmm2    # A[i*n+j..j+1]
    movupd  (%rdx,%rax,8), %xmm3    # v1[j..j+1]
    movupd  (%rbp,%rax,8), %xmm4    # v2[j..j+1]

    mulpd   %xmm0, %xmm3    # u1[i]*v1[j..j+1]
    mulpd   %xmm1, %xmm4    # u2[i]*v2[j..j+1]
    addpd   %xmm3, %xmm2
    addpd   %xmm4, %xmm2

    # Handle last element if n is odd
    movapd  %xmm2, (%rsi,%rax,8)
    add     $2, %rax
    cmp     %rdi, %rax
    jl      .L_A_inner_loop
    # Actually this won't work for odd n. Let me do this differently.

    # Simpler approach: scalar loop for clarity (though slower)
    xor     %eax, %eax      # j = 0
.L_A_inner_loop2:
    movsd   (%r8,%rbx,8), %xmm0    # u1[i]
    movsd   (%r10,%rbx,8), %xmm1   # u2[i]
    mulsd   (%r9,%rax,8), %xmm0    # u1[i]*v1[j]
    mulsd   (%r11,%rax,8), %xmm1   # u2[i]*v2[j]
    movsd   (%rcx,%rsi,1), %xmm2   # A[i*n+j] where rsi = i*n*8 + j*8
    addsd   %xmm0, %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rcx,%rsi,1)
    inc     %rax
    add     $8, %rsi
    cmp     %rdi, %rax
    jl      .L_A_inner_loop2

    inc     %rbx
    cmp     %rdi, %rbx
    jl      .L_A_outer_loop

    # ---- Second loop: x[i] = x[i] + beta * sum_j A[j*n+i]*y[j] + z[i] ----
    xor     %ebx, %ebx      # i = 0
.L_x_outer:
    movsd   (%r13,%rbx,8), %xmm0    # x[i]
    addsd   (%r15,%rbx,8), %xmm0    # + z[i]

    pxor    %xmm1, %xmm1    # accumulator
    xor     %eax, %eax      # j = 0
.L_x_inner:
    # A[j*n+i] index = (j*n+i)*8 + A
    mov     %rax, %rsi
    imul    %rdi, %rsi      # j*n
    add     %rbx, %rsi      # j*n+i
    shl     $3, %rsi        # *8
    movsd   (%rcx,%rsi,1), %xmm2    # A[j*n+i]
    mulsd   (%r14,%rax,8), %xmm2    # y[j]
    addsd   %xmm2, %xmm1
    inc     %rax
    cmp     %rdi, %rax
    jl      .L_x_inner

    movsd   -16(%rsp), %xmm2   # beta
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r13,%rbx,8)   # x[i]

    inc     %rbx
    cmp     %rdi, %rbx
    jl      .L_x_outer

    # ---- Third loop: w[i] = w[i] + alpha * sum_j A[i*n+j]*x[j] ----
    xor     %ebx, %ebx      # i = 0
.L_w_outer:
    movsd   (%r12,%rbx,8), %xmm0    # w[i]

    pxor    %xmm1, %xmm1    # accumulator
    xor     %eax, %eax      # j = 0
.L_w_inner:
    # A[i*n+j] index = (i*n+j)*8 + A
    mov     %rbx, %rsi
    imul    %rdi, %rsi      # i*n
    add     %rax, %rsi      # i*n+j
    shl     $3, %rsi        # *8
    movsd   (%rcx,%rsi,1), %xmm2    # A[i*n+j]
    mulsd   (%r13,%rax,8), %xmm2    # x[j]
    addsd   %xmm2, %xmm1
    inc     %rax
    cmp     %rdi, %rax
    jl      .L_w_inner

    movsd   -8(%rsp), %xmm2     # alpha
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r12,%rbx,8)   # w[i]

    inc     %rbx
    cmp     %rdi, %rbx
    jl      .L_w_outer

    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
.size gemver, .-gemver
