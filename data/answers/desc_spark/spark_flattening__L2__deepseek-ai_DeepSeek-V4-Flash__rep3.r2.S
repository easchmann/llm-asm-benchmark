.text
.globl spark_flattening

# spark_flattening(long n, const double *q, double *flat)
# rdi = n, rsi = q, rdx = flat
spark_flattening:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rsp
    
    mov %rdi, %r15          # n
    mov %rsi, %rbx          # q
    mov %rdx, %rbp          # flat

    test %r15, %r15
    jz .Lend

    # Compute f_0, f_1, f_2 first
    xor %r8, %r8
    call .compute_f
    movsd %xmm0, %xmm1      # f0
    mov $1, %r8
    call .compute_f
    movsd %xmm0, %xmm2      # f1
    mov $2, %r8
    call .compute_f
    movsd %xmm0, %xmm3      # f2

    # flat[0] = min(1, f0, f1)
    movsd .L_one(%rip), %xmm4
    minsd %xmm1, %xmm4
    minsd %xmm2, %xmm4
    movsd %xmm4, (%rbp)

    # If n == 1, done
    cmpq $1, %r15
    jle .Lend

    # Now loop: for i from 0 to n-1
    # We have f0 in xmm1, f1 in xmm2, f2 in xmm3
    # flat[i] = min(f_{i-1}, f_i, f_{i+1})
    # At i=0, f_{-1}=1
    # For i=0, we compute flat[0] already

    # Main loop structure:
    # We keep f_prev, f_cur, f_next and compute flat[i]
    # Start: i=0, f_prev=1, f_cur=f0, f_next=f1 (but flat[0] already done)
    # Then advance: f_prev=f0, f_cur=f1, f_next=f2 for i=1

    # For i=1:
    # flat[1] = min(f0, f1, f2)
    movsd %xmm1, %xmm4      # f0
    minsd %xmm2, %xmm4      # min(f0, f1)
    minsd %xmm3, %xmm4      # min(f0, f1, f2)
    movsd %xmm4, 8(%rbp)

    # If n == 2, done
    cmpq $2, %r15
    jle .Lend

    # Now loop from i=2 to n-1
    mov $2, %r12            # i = 2
    movsd %xmm2, %xmm13     # f_prev = f1
    movsd %xmm3, %xmm14     # f_cur = f2
    
    .Lloop:
        # Check if i < n
        cmpq %r15, %r12
        jge .Lend

        # Compute f_{i+1} = f_{r12+1}
        lea 1(%r12), %r8
        call .compute_f
        movsd %xmm0, %xmm15     # f_next

        # flat[i] = min(f_prev, f_cur, f_next)
        movsd %xmm13, %xmm4
        minsd %xmm14, %xmm4
        minsd %xmm15, %xmm4
        movsd %xmm4, (%rbp,%r12,8)

        # Advance: f_prev = f_cur, f_cur = f_next
        movaps %xmm14, %xmm13
        movaps %xmm15, %xmm14

        inc %r12
        jmp .Lloop

.Lend:
    popq %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

# ---------------------------------------------------------------------------
# Subroutine .compute_f:
# Input: r8 = j index
# Output: xmm0 = f_j
# Uses: rbx (q pointer), r15 (n)
# Preserves: all registers except xmm0, r8
# ---------------------------------------------------------------------------
.compute_f:
    # Compute p_{j-2}, p_{j+2} for denominator
    lea -2(%r8), %rax
    imulq $7, %rax
    addq %rbx, %rax
    movsd 32(%rax), %xmm0   # p_{j-2}

    lea 2(%r8), %rcx
    imulq $7, %rcx
    addq %rbx, %rcx
    movsd 32(%rcx), %xmm1   # p_{j+2}
    subsd %xmm0, %xmm1      # p_{j+2} - p_{j-2}
    movq %xmm1, %rax
    movq %rax, %rdx
    sarq $63, %rdx
    xorq %rdx, %rax
    subq %rdx, %rax
    movq %rax, %xmm1        # absolute value
    movsd .L_eta(%rip), %xmm2
    maxsd %xmm2, %xmm1      # denominator = max(eta, |...|)

    # Compute Dp_j = |p_{j+1} - p_{j-1}|
    lea -1(%r8), %rax
    imulq $7, %rax
    addq %rbx, %rax
    movsd 32(%rax), %xmm3   # p_{j-1}

    lea 1(%r8), %rcx
    imulq $7, %rcx
    addq %rbx, %rcx
    movsd 32(%rcx), %xmm4   # p_{j+1}
    subsd %xmm3, %xmm4      # p_{j+1} - p_{j-1}
    movq %xmm4, %rax
    movq %rax, %rdx
    sarq $63, %rdx
    xorq %rdx, %rax
    subq %rdx, %rax
    movq %rax, %xmm4        # |Dp_j|
    movsd %xmm4, %xmm5      # save |Dp_j| for later

    # b_j = |Dp_j| / denominator
    divsd %xmm1, %xmm4      # b_j

    # a_j = max(0, min(1, (0.85 - b_j) / 0.1))
    movsd .L_085(%rip), %xmm6
    subsd %xmm4, %xmm6      # 0.85 - b_j
    divsd .L_01(%rip), %xmm6
    xorpd %xmm7, %xmm7
    maxsd %xmm7, %xmm6
    movsd .L_one(%rip), %xmm7
    minsd %xmm7, %xmm6      # a_j in xmm6

    # Z_j = |Dp_j| / (gamma_j * p_j)
    mov %r8, %rax
    imulq $7, %rax
    addq %rbx, %rax
    movsd 32(%rax), %xmm7   # p_j
    movsd 40(%rax), %xmm8   # gamma_j
    mulsd %xmm7, %xmm8      # gamma * p
    divsd %xmm8, %xmm5      # Z_j

    # Check u_{j+1} < u_{j-1}
    lea -1(%r8), %rax
    imulq $7, %rax
    addq %rbx, %rax
    movsd 8(%rax), %xmm9    # u_{j-1}

    lea 1(%r8), %rcx
    imulq $7, %rcx
    addq %rbx, %rcx
    movsd 8(%rcx), %xmm10   # u_{j+1}
    comisd %xmm9, %xmm10    # compare u_{j+1} and u_{j-1}
    jb .Lcondition

    # u_{j+1} >= u_{j-1}: f_j = 1
    movsd .L_one(%rip), %xmm0
    ret

.Lcondition:
    # f_j = max(a_j, min(1, (0.75 - Z_j) / 0.5))
    movsd .L_075(%rip), %xmm11
    subsd %xmm5, %xmm11     # 0.75 - Z_j
    divsd .L_05(%rip), %xmm11
    movsd .L_one(%rip), %xmm12
    minsd %xmm12, %xmm11
    maxsd %xmm6, %xmm11
    movsd %xmm11, %xmm0
    ret

.section .rodata
.align 8
.L_eta:   .double 1e-99
.L_085:   .double 0.85
.L_075:   .double 0.75
.L_01:    .double 0.1
.L_05:    .double 0.5
.L_one:   .double 1.0
