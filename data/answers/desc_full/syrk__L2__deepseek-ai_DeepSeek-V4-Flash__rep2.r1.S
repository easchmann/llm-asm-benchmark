    .text
    .globl  syrk
    .type   syrk, @function

syrk:
    # Save callee-saved registers
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Arguments:
    # rdi = n
    # rsi = m
    # xmm0 = alpha
    # xmm1 = beta
    # rdx = C (n x n)
    # rcx = A (n x m)

    mov     %rdi, %r12              # n
    mov     %rsi, %r13              # m
    mov     %rdx, %r14              # C
    mov     %rcx, %r15              # A

    # C is n x n, row-major: element (i,j) at i*n + j
    # A is n x m, row-major: element (i,k) at i*m + k

    xor     %r8, %r8                # i = 0
.Li_loop:
    cmp     %r12, %r8
    jge     .Ldone

    xor     %r9, %r9                # j = 0
.Lj_loop:
    cmp     %r8, %r9
    jg      .Lnext_i

    # Compute dot product of row i and row j of A: sum_k A[i*m+k]*A[j*m+k]
    xor     %r10, %r10              # k = 0
    # Use xmm2 for scalar accumulation
    vxorpd  %xmm2, %xmm2, %xmm2    # sum = 0.0

.Lk_loop:
    cmp     %r13, %r10
    jge     .Ldot_done

    # Load A[i*m + k]
    mov     %r8, %rax
    imul    %r13, %rax              # i*m
    add     %r10, %rax
    lea     (%r15,%rax,8), %rax     # address
    vmovsd  (%rax), %xmm3          # a_ik

    # Load A[j*m + k]
    mov     %r9, %rbx
    imul    %r13, %rbx              # j*m
    add     %r10, %rbx
    lea     (%r15,%rbx,8), %rbx     # address
    vmovsd  (%rbx), %xmm4          # a_jk

    vmulpd  %xmm4, %xmm3, %xmm3    # a_ik * a_jk
    vaddpd  %xmm3, %xmm2, %xmm2    # sum += product

    inc     %r10
    jmp     .Lk_loop

.Ldot_done:
    # sum is in xmm2[0]
    # Load C[i*n + j]
    mov     %r8, %rax
    imul    %r12, %rax              # i*n
    add     %r9, %rax
    lea     (%r14,%rax,8), %rax
    vmovsd  (%rax), %xmm3          # c_val

    # result = alpha * sum + beta * c_val
    vmulsd  %xmm2, %xmm0, %xmm2    # alpha * sum
    vmulsd  %xmm3, %xmm1, %xmm3    # beta * c_val
    vaddsd  %xmm3, %xmm2, %xmm2    # result

    vmovsd  %xmm2, (%rax)          # store lower triangle

    inc     %r9
    jmp     .Lj_loop

.Lnext_i:
    inc     %r8
    jmp     .Li_loop

.Ldone:
    # Restore callee-saved registers
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   syrk, .-syrk
