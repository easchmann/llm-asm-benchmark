.text
.globl gemver
gemver:
    # Save callee-saved registers
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $64, %rsp       # allocate local variables

    # Arguments:
    # rdi = n, rsi = alpha, rdx = beta, rcx = A, r8 = u1, r9 = v1
    # Stack: 16(%rbp)=u2, 24(%rbp)=v2, 32(%rbp)=w, 40(%rbp)=x, 48(%rbp)=y, 56(%rbp)=z

    # Save alpha and beta
    movsd   %xmm0, -8(%rbp)   # alpha
    movsd   %xmm1, -16(%rbp)  # beta

    # Load pointers
    mov     16(%rbp), %r10    # u2
    mov     24(%rbp), %r11    # v2
    mov     32(%rbp), %r12    # w
    mov     40(%rbp), %r13    # x
    mov     48(%rbp), %r14    # y
    mov     56(%rbp), %r15    # z

    # Save n for multiple loops
    mov     %rdi, %rbx

    # ---- First loop: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j] ----
    xor     %rsi, %rsi        # i = 0
.L_A_outer:
    # Load u1[i], u2[i] and broadcast
    movsd   (%r8,%rsi,8), %xmm0
    movddup %xmm0, %xmm0      # broadcast u1[i]
    movsd   (%r10,%rsi,8), %xmm1
    movddup %xmm1, %xmm1      # broadcast u2[i]

    # Compute A + i*n*8
    mov     %rsi, %rax
    imul    %rbx, %rax
    shl     $3, %rax
    lea     (%rcx,%rax), %r9   # row pointer

    xor     %rdx, %rdx        # j = 0
.L_A_inner:
    movsd   (%r9,%rdx,8), %xmm2   # A[i*n+j]
    movsd   (%r9,%rdx,8), %xmm3   # temp for v1
    movsd   (%r9,%rdx,8), %xmm4   # temp for v2
    
    # Actually need to load v1[j], v2[j]
    movsd   (%r11,%rdx,8), %xmm3   # v1[j]
    movsd   (%r15,%rdx,8), %xmm4   # v2[j] - wait, r15 is z, not v2!
    
    # This is wrong. Let me redo with proper registers.
    # v2 is in r11, so v2[j] is (%r11,%rdx,8)
    # v1 is in r9, but r9 is now used for row pointer. Need to save v1.
    
    # Let me use a cleaner approach with local variables.
    
    # Just do it scalar for correctness:
    movsd   (%r8,%rsi,8), %xmm0    # u1[i]
    mulsd   (%r9,%rdx,8), %xmm0    # u1[i]*v1[j] - but v1 is at (%r9? no)
    
    # I need to be more careful. Save v1 pointer in a local variable.
    mov     %r9, -24(%rbp)    # save v1
    
    # Redo first loop properly:
    # rdi=n, rcx=A, r8=u1, r9=v1 (original), r10=u2, r11=v2, r12=w, r13=x, r14=y, r15=z
    
.L_A_loop_i:
    # Load u1[i], u2[i]
    movsd   (%r8,%rsi,8), %xmm0
    movddup %xmm0, %xmm0      # broadcast u1[i]
    movsd   (%r10,%rsi,8), %xmm1
    movddup %xmm1, %xmm1      # broadcast u2[i]
    
    # Compute row offset
    mov     %rsi, %rax
    imul    %rbx, %rax
    shl     $3, %rax
    lea     (%rcx,%rax), %rdi   # row pointer
    
    xor     %rdx, %rdx        # j = 0
.L_A_loop_j:
    movsd   (%rdi,%rdx,8), %xmm2      # A[i*n+j]
    movsd   (%r9,%rdx,8), %xmm3       # v1[j]
    movsd   (%r11,%rdx,8), %xmm4      # v2[j]
    
    mulpd   %xmm0, %xmm3      # u1[i]*v1[j]
    mulpd   %xmm1, %xmm4      # u2[i]*v2[j]
    addpd   %xmm3, %xmm2
    addpd   %xmm4, %xmm2
    movsd   %xmm2, (%rdi,%rdx,8)      # A[i*n+j] = ...
    
    inc     %rdx
    cmp     %rbx, %rdx
    jl      .L_A_loop_j
    
    inc     %rsi
    cmp     %rbx, %rsi
    jl      .L_A_loop_i

    # ---- Second loop: x[i] = x[i] + beta * sum_j A[j*n+i]*y[j] + z[i] ----
    xor     %rsi, %rsi        # i = 0
.L_x_loop_i:
    movsd   (%r13,%rsi,8), %xmm0    # x[i]
    addsd   (%r15,%rsi,8), %xmm0    # + z[i]
    
    pxor    %xmm3, %xmm3      # accumulator
    xor     %rdx, %rdx        # j = 0
.L_x_loop_j:
    # A[j*n+i] = A + (j*n+i)*8
    mov     %rdx, %rax
    imul    %rbx, %rax        # j*n
    add     %rsi, %rax        # j*n+i
    shl     $3, %rax
    movsd   (%rcx,%rax), %xmm1    # A[j*n+i]
    mulsd   (%r14,%rdx,8), %xmm1  # * y[j]
    addsd   %xmm1, %xmm3
    
    inc     %rdx
    cmp     %rbx, %rdx
    jl      .L_x_loop_j
    
    movsd   -16(%rbp), %xmm1  # beta
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm0
    movsd   %xmm0, (%r13,%rsi,8)   # x[i]
    
    inc     %rsi
    cmp     %rbx, %rsi
    jl      .L_x_loop_i

    # ---- Third loop: w[i] = w[i] + alpha * sum_j A[i*n+j]*x[j] ----
    xor     %rsi, %rsi        # i = 0
.L_w_loop_i:
    movsd   (%r12,%rsi,8), %xmm0    # w[i]
    
    pxor    %xmm3, %xmm3      # accumulator
    xor     %rdx, %rdx        # j = 0
.L_w_loop_j:
    # A[i*n+j] = A + (i*n+j)*8
    mov     %rsi, %rax
    imul    %rbx, %rax        # i*n
    add     %rdx, %rax        # i*n+j
    shl     $3, %rax
    movsd   (%rcx,%rax), %xmm1    # A[i*n+j]
    mulsd   (%r13,%rdx,8), %xmm1  # * x[j]
    addsd   %xmm1, %xmm3
    
    inc     %rdx
    cmp     %rbx, %rdx
    jl      .L_w_loop_j
    
    movsd   -8(%rbp), %xmm1   # alpha
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm0
    movsd   %xmm0, (%r12,%rsi,8)   # w[i]
    
    inc     %rsi
    cmp     %rbx, %rsi
    jl      .L_w_loop_i

    # Restore registers and return
    add     $64, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
.size gemver, .-gemver
