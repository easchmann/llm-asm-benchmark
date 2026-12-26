.text
.globl trmm
.type trmm, @function

trmm:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Arguments: rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
    movq    %rdi, %r12        # m
    movq    %rsi, %r13        # n
    movsd   %xmm0, %xmm15     # alpha

    # Process rows from m-1 down to 0
    leaq    -1(%r12), %r14    # i = m-1
.Li_loop:
    cmpq    $0, %r14
    jl      .Li_done

    # Process columns j = 0 to n-1
    xorl    %r15d, %r15d      # j = 0
.Lj_loop:
    cmpq    %r13, %r15
    jge     .Lj_done

    # Compute sum for B[i][j]
    xorpd   %xmm0, %xmm0      # acc = 0
    leaq    1(%r14), %rbx     # k = i+1
    cmpq    %r12, %rbx
    jge     .Lsum_done

.Lk_loop:
    # A[k*0 + i] = A[k][i] but we need k*m + i
    movq    %rbx, %rax
    imulq   %r12, %rax        # k * m
    addq    %r14, %rax        # + i
    shlq    $3, %rax          # * 8
    movsd   (%rdx,%rax), %xmm1

    # B[k*n + j]
    movq    %rbx, %rax
    imulq   %r13, %rax        # k * n
    addq    %r15, %rax        # + j
    shlq    $3, %rax
    movsd   (%rcx,%rax), %xmm2

    mulsd   %xmm1, %xmm2      # A[k][i] * B[k][j]
    addsd   %xmm2, %xmm0      # acc += product

    incq    %rbx
    cmpq    %r12, %rbx
    jl      .Lk_loop

.Lsum_done:
    # B[i][j] = alpha * (B[i][j] + acc)
    movq    %r14, %rax
    imulq   %r13, %rax
    addq    %r15, %rax
    shlq    $3, %rax
    movsd   (%rcx,%rax), %xmm1
    addsd   %xmm1, %xmm0      # B[i][j] + acc
    mulsd   %xmm15, %xmm0     # * alpha
    movsd   %xmm0, (%rcx,%rax)

    incq    %r15
    jmp     .Lj_loop

.Lj_done:
    decq    %r14
    jmp     .Li_loop

.Li_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size trmm, .-trmm
.section .note.GNU-stack,"",@progbits
