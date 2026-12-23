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
    subq $8, %rsp

    mov %rdi, %rax          # n
    mov %rsi, %rbx          # q
    mov %rdx, %rbp          # flat

    test %rax, %rax
    jz .Lend                # n == 0, nothing to do

    # Constants
    movsd .L_eta(%rip), %xmm14       # eta = 1e-99
    movsd .L_alpha_low(%rip), %xmm15 # 0.75

    # We need to compute f_j for j = -1 .. n
    # f_prev (for j = -1) = 1.0
    movsd .L_one(%rip), %xmm0
    movsd %xmm0, -8(%rsp)    # store f_prev at rsp-8

    # Compute f_0 (j=0)
    xor %r8, %r8
    call .compute_one_f_j
    movsd %xmm0, %xmm1      # f0 in xmm1

    # Compute f_1 (j=1)
    mov $1, %r8
    call .compute_one_f_j
    movsd %xmm0, %xmm2      # f1 in xmm2

    # flat[0] = min(f_{-1}, f0, f1)
    movsd -8(%rsp), %xmm3   # f_{-1}
    minsd %xmm1, %xmm3
    minsd %xmm2, %xmm3
    movsd %xmm3, (%rbp)     # flat[0]

    # If n == 1, done
    cmpq $1, %rax
    jle .Lend

    # Precompute f_2 for i=1 (need f_{2})
    mov $2, %r8
    call .compute_one_f_j
    movsd %xmm0, %xmm4      # temp f2

    # Now begin main loop: i from 1 to n-1
    # Registers:
    # xmm1 = f_cur (f_i)  (currently f1)
    # xmm2 = f_next (f_{i+1})  (currently f2)
    # -8(%rsp) = f_prev
    mov $1, %rcx            # i = 1

.Lloop:
    # flat[i] = min(f_prev, f_cur, f_next)
    movsd -8(%rsp), %xmm3
    minsd %xmm1, %xmm3
    minsd %xmm2, %xmm3
    movsd %xmm3, (%rbp,%rcx,8)   # flat[i]

    # Check if done
    inc %rcx
    cmpq %rax, %rcx
    jge .Lend

    # Update for next iteration:
    # f_prev = f_cur
    movsd %xmm1, -8(%rsp)
    # f_cur = f_next
    movaps %xmm2, %xmm1
    # compute f_next for j = i+1 (since i was incremented)
    lea (%rcx), %r8        # j = i (current rcx value)
    call .compute_one_f_j
    movsd %xmm0, %xmm2

    jmp .Lloop

.Lend:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

# ---------------------------------------------------------------------------
# Subroutine .compute_one_f_j:
# Input: r8 = j (the j index, can be from 0 to n)
# Uses q base in rbx, n in rax
# Output: xmm0 = f_j
# Preserves rbx, rbp, rsi, rdi, rdx
# Clobbers rax, rcx, rdx, r8-r11, xmm0-xmm13 (except xmm14,xmm15 preserved)
# ---------------------------------------------------------------------------
.compute_one_f_j:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    # Store r8 (j) in rbp for later
    mov %r8, %rbp

    # Compute p_{j-2}, p_{j+2} for denominator
    lea -2(%rbp), %rax      # j-2
    imulq $7, %rax
    addq %rbx, %rax
    movsd 32(%rax), %xmm0   # p_{j-2} (offset 4*8=32)
    
    lea 2(%rbp), %rcx       # j+2
    imulq $7, %rcx
    addq %rbx, %rcx
    movsd 32(%rcx), %xmm1   # p_{j+2}
    subsd %xmm0, %xmm1      # p_{j+2} - p_{j-2}
    andpd .L_abs_mask(%rip), %xmm1   # |...|
    maxsd %xmm14, %xmm1     # max(eta, |...|) -> denominator

    # Compute Dp_j = |p_{j+1} - p_{j-1}|
    lea -1(%rbp), %rax
    imulq $7, %rax
    addq %rbx, %rax
    movsd 32(%rax), %xmm2   # p_{j-1}
    
    lea 1(%rbp), %rcx
    imulq $7, %rcx
    addq %rbx, %rcx
    movsd 32(%rcx), %xmm3   # p_{j+1}
    subsd %xmm2, %xmm3      # p_{j+1} - p_{j-1}
    andpd .L_abs_mask(%rip), %xmm3   # |Dp_j|
    movaps %xmm3, %xmm4     # save Dp_j for later

    # b_j = Dp_j / denominator
    divsd %xmm1, %xmm3      # b_j

    # a_j = max(0, min(1, (0.85 - b_j) / 0.1))
    movsd .L_high_85(%rip), %xmm1   # 0.85
    subsd %xmm3, %xmm1      # 0.85 - b_j
    movsd .L_div_factor(%rip), %xmm2   # 0.1
    divsd %xmm2, %xmm1
    xorpd %xmm0, %xmm0
    maxsd %xmm0, %xmm1
    movsd .L_one(%rip), %xmm0
    minsd %xmm0, %xmm1      # a_j in xmm1

    # Z_j = Dp_j / (gamma_j * p_j)
    lea (%rbp), %rax
    imulq $7, %rax
    addq %rbx, %rax
    movsd 32(%rax), %xmm2   # p_j
    movsd 40(%rax), %xmm3   # gamma_j
    mulsd %xmm2, %xmm3      # gamma * p
    movaps %xmm4, %xmm5     # Dp_j
    divsd %xmm3, %xmm5      # Z_j

    # Check u_{j+1} < u_{j-1}
    # u = velocity x at index 1 (offset 8)
    lea -1(%rbp), %rax
    imulq $7, %rax
    addq %rbx, %rax
    movsd 8(%rax), %xmm6    # u_{j-1}
    
    lea 1(%rbp), %rcx
    imulq $7, %rcx
    addq %rbx, %rcx
    movsd 8(%rcx), %xmm7    # u_{j+1}
    comisd %xmm6, %xmm7     # compare u_{j+1} and u_{j-1} (CF=1 if u_{j+1} < u_{j-1})
    jb .Luse_condition

    # u_{j+1} >= u_{j-1}: f_j = 1
    movsd .L_one(%rip), %xmm0
    jmp .Lstore_f

.Luse_condition:
    # f_j = max(a_j, min(1, (0.75 - Z_j) / 0.5))
    movsd .L_alpha_low(%rip), %xmm8  # 0.75
    subsd %xmm5, %xmm8      # 0.75 - Z_j
    movsd .L_half(%rip), %xmm9       # 0.5
    divsd %xmm9, %xmm8
    movsd .L_one(%rip), %xmm0
    minsd %xmm0, %xmm8
    maxsd %xmm1, %xmm8
    movaps %xmm8, %xmm0

.Lstore_f:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.section .rodata
.L_eta:    .double 1e-99
.L_alpha_low: .double 0.75
.L_high_85: .double 0.85
.L_div_factor: .double 0.1
.L_one:    .double 1.0
.L_half:   .double 0.5
.L_abs_mask: .quad 0x7FFFFFFFFFFFFFFF
