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
    # We'll load full constants in registers later

    # We need to compute f_j for j = -1 .. n (since we need i from 0..n-1, f for i-1, i, i+1)
    # So f indexes from j_min = -1 to j_max = n

    # Allocate space to store f values: we'll store f[-1] in a local variable
    # Since n can be large, we'll compute on the fly without storing all, but we need f[i+1] when computing flat_i
    # So we must keep previous two f values.
    # Approach: compute f_0, f_1, ..., f_{n-1} and f_n, set flat accordingly.
    # Initialize f_prev (for j = -1) = 1.0 (since f defaults to 1)
    # We'll compute f_j for j = 0..n, and for flat[i] we use f_{i-1}, f_i, f_{i+1}

    mov $1.0, %xmm0          # f_prev = 1.0 (for j = -1)
    movsd %xmm0, -8(%rsp)    # store f_prev at rsp-8 (local)

    # Now compute f_0
    # j = 0: compute b_0, Z_0, a_0, f_0

    call .compute_f_j        # subroutine to compute f_j with j in rax? We'll use inline code
    # Actually, we'll write a loop that computes f_j for j = 0..n and uses previous two

    # Main loop: for i from 0 to n-1:
    # We need f_{i-1}, f_i, f_{i+1}
    # We'll maintain: f_prev2 = f_{i-1}, f_prev1 = f_i, and compute f_next = f_{i+1}
    # For i=0: we need f_{-1}, f_0, f_1 -> we'll compute f_0 and f_1 first

    # Compute f_0 (j=0)
    xor %r8, %r8            # j = 0
    call .compute_one_f_j    # Inline subroutine to compute f_j and return in xmm0
    movsd %xmm0, %xmm1      # f0 in xmm1
    # For flat[0] later we need f_{-1}, f_0, f_1; we have f_{-1} from stack, f0 now.

    # Compute f_1 (j=1)
    mov $1, %r8
    call .compute_one_f_j
    movsd %xmm0, %xmm2      # f1 in xmm2

    # Store f_prev2 = f_prev (f_{-1}), f_prev1 = f0, f_next = f1
    # But we'll structure loop as:

    # Initialize loop with i=0:
    # flat[0] = min(f_prev, f0, f1)
    movsd -8(%rsp), %xmm3   # f_{-1}
    # min(f_prev, f0, f1)
    minsd %xmm1, %xmm3
    minsd %xmm2, %xmm3
    movsd %xmm3, (%rbp)     # flat[0]

    # Now loop i from 1 to n-1:
    # At each step, we have f_prev (f_{i-1}), f_cur (f_i), and need f_next (f_{i+1})
    # We'll shift: f_prev becomes f_cur, f_cur becomes f_next, compute new f_next

    mov $1, %rcx            # i = 1 (since flat[0] done)
    cmpq %rcx, %rax         # compare n vs i
    jle .Lend               # if n <= 1, done

    # Precompute f_2 for i=1 (need f_{2})
    mov $2, %r8
    call .compute_one_f_j
    movsd %xmm0, %xmm4      # temp f_next2

    # Adjust registers: from now on:
    # xmm1 = f_cur (f_i)  (currently f1)
    # xmm2 = f_next (f_{i+1})  (currently f2)
    # local stack: f_prev (f_{i-1}) stored at -8(rsp) will be updated each iteration

    # Loop starts
.Lloop:
    # At loop start: xmm1 = f_cur, xmm2 = f_next, stack has f_prev
    # Compute flat[i] = min(f_prev, f_cur, f_next)
    movsd -8(%rsp), %xmm3
    minsd %xmm1, %xmm3
    minsd %xmm2, %xmm3
    movsd %xmm3, (%rbp,%rcx,8)   # flat[i]

    # Update for next iteration:
    # f_prev = f_cur
    movsd %xmm1, -8(%rsp)
    # f_cur = f_next
    movaps %xmm2, %xmm1
    # compute f_next for j = i+2
    lea 2(%rcx), %r8        # j = i+2
    call .compute_one_f_j
    movsd %xmm0, %xmm2

    inc %rcx
    cmpq %rax, %rcx
    jl .Lloop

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
# Clobbers rax, rcx, rdx, r8-r11, xmm0-xmm13 (except xmm14,xmm15 preserved? We'll keep them)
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

    # Compute indices for q arrays:
    # q[7*(i+3)+v] for i = j-2, j-1, j, j+1, j+2
    # For b_j: Dp_j = |p_{j+1} - p_{j-1}|, denominator = max(eta, |p_{j+2} - p_{j-2}|)
    # p = index 4 (0-based: density=0, vx=1, vy=2, vz=3, pressure=4, gamma=5, e=6)

    lea -2(%rbp), %rax      # j-2
    imulq $7, %rax
    addq %rbx, %rax
    movsd 32(%rax), %xmm0   # p_{j-2}
    lea 4(%rbp), %rcx       # j+2
    imulq $7, %rcx
    addq %rbx, %rcx
    movsd 32(%rcx), %xmm1   # p_{j+2}
    subsd %xmm0, %xmm1      # p_{j+2} - p_{j-2}
    andpd .L_abs_mask(%rip), %xmm1   # |...|
    maxsd %xmm14, %xmm1     # max(eta, |...|) -> denominator

    # Dp_j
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

    # a_j: (0.85 - b_j) / (0.85 - 0.75) = (0.85 - b_j) / 0.1
    movsd .L_high_85(%rip), %xmm1   # 0.85
    subsd %xmm3, %xmm1      # 0.85 - b_j
    movsd .L_div_factor(%rip), %xmm2   # 0.1 (since 0.85-0.75)
    divsd %xmm2, %xmm1
    # max(0, min(1, ...))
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

    # Now check u_{j+1} < u_{j-1} to decide f_j
    # u = velocity x at index 1
    lea -1(%rbp), %rax
    imulq $7, %rax
    addq %rbx, %rax
    movsd 8(%rax), %xmm6    # u_{j-1}
    lea 1(%rbp), %rcx
    imulq $7, %rcx
    addq %rbx, %rcx
    movsd 8(%rcx), %xmm7    # u_{j+1}
    comisd %xmm6, %xmm7     # compare u_{j+1} and u_{j-1} (CF = 1 if u_{j+1} < u_{j-1})
    jb .Luse_condition

    # u_{j+1} >= u_{j-1}: f_j = 1
    movsd .L_one(%rip), %xmm0
    jmp .Lstore_f

.Luse_condition:
    # f_j = max(a_j, min(1, (0.75 - Z_j) / (0.75 - 0.25)))
    # (0.75 - Z_j) / 0.5
    movsd .L_alpha_low(%rip), %xmm8  # 0.75
    subsd %xmm5, %xmm8      # 0.75 - Z_j
    movsd .L_half(%rip), %xmm9       # 0.5 (since 0.75-0.25)
    divsd %xmm9, %xmm8
    # min(1, ...)
    movsd .L_one(%rip), %xmm0
    minsd %xmm0, %xmm8
    # max(a_j, ...)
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

# Constants
.section .rodata
.L_eta:    .double 1e-99
.L_alpha_low: .double 0.75
.L_high_85: .double 0.85
.L_div_factor: .double 0.1  # (0.85 - 0.75)
.L_one:    .double 1.0
.L_half:   .double 0.5      # (0.75 - 0.25)
.L_abs_mask: .quad 0x7FFFFFFFFFFFFFFF  # for absolute value of double
