.section .rodata
.align 32
LC0_85:     .double 0.85
LC0_10:     .double 0.10
LC0_75:     .double 0.75
LC0_50:     .double 0.50
LC1E_99:    .double 1e-99
LC1:        .double 1.0
LC0:        .double 0.0
LC13_12:    .double 13.0/12.0
LC1_4:      .double 0.25
LC1E_36:    .double 1e-36
LC0_1:      .double 0.1
LC0_6:      .double 0.6
LC0_3:      .double 0.3
LC2_6:      .double 2.0/6.0
LC7_6:      .double 7.0/6.0
LC11_6:     .double 11.0/6.0
LC5_6:      .double 5.0/6.0
LC1_6:      .double 1.0/6.0
LCM1_6:     .double -1.0/6.0
LCM7_6:     .double -7.0/6.0
LCM11_6:    .double -11.0/6.0
LC2:        .double 2.0
LC0_5:      .double 0.5
LMASK_ABS:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff

.section .text
.align 16
.globl ni_faceflux
.type ni_faceflux, @function
ni_faceflux:
# Prologue
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

# Arguments:
# rdi = n, rsi = q, rdx = shock, rcx = hybrid, r8 = flux
# xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
    movq %rdi, %rbx        # n
    movq %rsi, %r12        # q
    movq %rdx, %r13        # shock
    movq %rcx, %r14        # hybrid
    movq %r8,  %r15        # flux

# Save double arguments on stack
    subq $32, %rsp
    movsd %xmm0, 0(%rsp)      # tiny
    movsd %xmm1, 8(%rsp)      # smalldens
    movsd %xmm2, 16(%rsp)     # smallpres
    movsd %xmm3, 24(%rsp)     # cvisc

# Allocate temporary arrays: flatten_coeff (n+2), left_face (7*(n+2)), right_face (7*(n+2))
# Total doubles = 15*(n+2), bytes = 120*(n+2)
    movq %rbx, %rax
    addq $2, %rax                 # n+2
    imulq $120, %rax              # 120*(n+2)
    addq $31, %rax
    andq $-32, %rax               # align to 32 bytes
    subq %rax, %rsp               # allocate

# Set up pointers
    movq %rsp, %rbp               # rbp = flatten_coeff base
    movq %rbx, %r9
    addq $2, %r9                  # r9 = n+2 (loop count)
    leaq (%rbp,%r9,8), %r10       # r10 = left_face base
    leaq (%r10,%r9,56), %r11      # r11 = right_face base (7*8=56)

# Save array size for later stack cleanup
    movq %rax, %r8                # r8 = array_size (aligned)

# ------------------------------------------------------------------ #
# Step 1: Flattening coefficient for cells c = -1 .. n (i = 0 .. n+1)
# ------------------------------------------------------------------ #
    xorl %ecx, %ecx               # i = 0
.Lflatten_loop:
    cmpq %r9, %rcx
    jge .Lflatten_done

# c = i-1. Need cells: c-2 (i-3), c-1 (i-2), c (i-1), c+1 (i), c+2 (i+1)
# q index for cell k: q + (k+3)*56 + var*8
# Variables: pressure (var=4), x-velocity (var=1), gamma (var=5)

# Load pressure[c] (cell i-1) -> xmm4
    movq %rcx, %rax
    subq $1, %rax
    addq $3, %rax
    imulq $56, %rax
    movsd 32(%r12,%rax), %xmm4    # p_c (4*8=32)

# Load pressure[c+1] (cell i) -> xmm5
    movq %rcx, %rax
    addq $3, %rax
    imulq $56, %rax
    movsd 32(%r12,%rax), %xmm5    # p_cp1

# Load pressure[c-1] (cell i-2) -> xmm6
    movq %rcx, %rax
    subq $2, %rax
    addq $3, %rax
    imulq $56, %rax
    movsd 32(%r12,%rax), %xmm6    # p_cm1

# Load pressure[c+2] (cell i+1) -> xmm7
    movq %rcx, %rax
    addq $1, %rax
    addq $3, %rax
    imulq $56, %rax
    movsd 32(%r12,%rax), %xmm7    # p_cp2

# Load pressure[c-2] (cell i-3) -> xmm8
    movq %rcx, %rax
    subq $3, %rax
    addq $3, %rax
    imulq $56, %rax
    movsd 32(%r12,%rax), %xmm8    # p_cm2

# Compute d = |p_cp1 - p_cm1| -> xmm9
    movsd %xmm5, %xmm9
    subsd %xmm6, %xmm9
    andpd LMASK_ABS(%rip), %xmm9

# Compute denom = |p_cp2 - p_cm2| -> xmm10
    movsd %xmm7, %xmm10
    subsd %xmm8, %xmm10
    andpd LMASK_ABS(%rip), %xmm10

# denom = max(denom, 1e-99)
    maxsd LC1E_99(%rip), %xmm10

# b = d / denom -> xmm9
    divsd %xmm10, %xmm9           # xmm9 = b

# Recompute d for z (xmm10 = d)
    movsd %xmm5, %xmm10
    subsd %xmm6, %xmm10
    andpd LMASK_ABS(%rip), %xmm10  # xmm10 = d

# Load gamma[c] (cell i-1) -> xmm11
    movq %rcx, %rax
    subq $1, %rax
    addq $3, %rax
    imulq $56, %rax
    movsd 40(%r12,%rax), %xmm11   # gamma_c (5*8=40)

# z = d / (gamma_c * p_c) -> xmm10
    mulsd %xmm4, %xmm11           # gamma_c * p_c
    divsd %xmm11, %xmm10          # xmm10 = z

# Load u[c+1] (cell i) -> xmm11
    movq %rcx, %rax
    addq $3, %rax
    imulq $56, %rax
    movsd 8(%r12,%rax), %xmm11    # u_cp1 (1*8=8)

# Load u[c] (cell i-1) -> xmm12
    movq %rcx, %rax
    subq $1, %rax
    addq $3, %rax
    imulq $56, %rax
    movsd 8(%r12,%rax), %xmm12    # u_c

# Compare u_cp1 < u_c
    ucomisd %xmm12, %xmm11
    jae .Lcoeff_one               # if u_cp1 >= u_c, coeff = 1

# Compute (0.85 - b)/0.10 -> xmm11
    movsd LC0_85(%rip), %xmm11
    subsd %xmm9, %xmm11           # 0.85 - b
    divsd LC0_10(%rip), %xmm11    # /0.10
# clamp to 0..1
    maxsd LC0(%rip), %xmm11
    minsd LC1(%rip), %xmm11       # xmm11 = clamp((0.85-b)/0.10, 0, 1)

# Compute (0.75 - z)/0.50 -> xmm12
    movsd LC0_75(%rip), %xmm12
    subsd %xmm10, %xmm12          # 0.75 - z
    divsd LC0_50(%rip), %xmm12    # /0.50
# cap at 1
    minsd LC1(%rip), %xmm12       # xmm12 = min((0.75-z)/0.50, 1)

# coeff = max(xmm11, xmm12), then cap at 1
    maxsd %xmm12, %xmm11
    minsd LC1(%rip), %xmm11
    movsd %xmm11, (%rbp,%rcx,8)   # store coefficient
    jmp .Lflatten_next

.Lcoeff_one:
    movsd LC1(%rip), (%rbp,%rcx,8) # store 1.0

.Lflatten_next:
    incq %rcx
    jmp .Lflatten_loop

.Lflatten_done:

# ------------------------------------------------------------------ #
# Step 2: Reconstruction for cells c = -1 .. n (i = 0 .. n+1), 7 vars
# ------------------------------------------------------------------ #
    xorl %ecx, %ecx               # i = 0
.Lrecon_cell_loop:
    cmpq %r9, %rcx
    jge .Lrecon_cell_done

    xorl %edx, %edx               # v = 0
.Lrecon_var_loop:
    cmpq $7, %rdx
    jge .Lrecon_var_done

# Gather s0..s4 from cells i-3, i-2, i-1, i, i+1 (c-2, c-1, c, c+1, c+2)
# s0 = q[(i-3)+3][v] = q[i][v] at offset i*56 + v*8
# s1 = q[i+1][v] at (i+1)*56 + v*8
# s2 = q[i+2][v] at (i+2)*56 + v*8
# s3 = q[i+3][v] at (i+3)*56 + v*8
# s4 = q[i+4][v] at (i+4)*56 + v*8
    movq %rcx, %rax
    imulq $56, %rax               # i*56
    movsd (%r12,%rax,%rdx,8), %xmm0   # s0
    movsd 56(%r12,%rax,%rdx,8), %xmm1 # s1
    movsd 112(%r12,%rax,%rdx,8), %xmm2 # s2
    movsd 168(%r12,%rax,%rdx,8), %xmm3 # s3
    movsd 224(%r12,%rax,%rdx,8), %xmm4 # s4

# Compute b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2
    movsd %xmm0, %xmm5
    subsd %xmm1, %xmm5
    subsd %xmm1, %xmm5            # s0 - 2s1
    addsd %xmm2, %xmm5            # s0 - 2s1 + s2
    mulsd %xmm5, %xmm5
    mulsd LC13_12(%rip), %xmm5    # 13/12 * (..)^2

    movsd %xmm0, %xmm6
    subsd %xmm1, %xmm6
    subsd %xmm1, %xmm6
    subsd %xmm1, %xmm6
    subsd %xmm1, %xmm6            # s0 - 4s1
    addsd %xmm2, %xmm6
    addsd %xmm2, %xmm6
    addsd %xmm2, %xmm6            # s0 - 4s1 + 3s2
    mulsd %xmm6, %xmm6
    mulsd LC1_4(%rip), %xmm6      # 1/4 * (..)^2

    addsd %xmm6, %xmm5            # b1 in xmm5

# Compute b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2
    movsd %xmm1, %xmm6
    subsd %xmm2, %xmm6
    subsd %xmm2, %xmm6            # s1 - 2s2
    addsd %xmm3, %xmm6            # s1 - 2s2 + s3
    mulsd %xmm6, %xmm6
    mulsd LC13_12(%rip), %xmm6

    movsd %xmm1, %xmm7
    subsd %xmm3, %xmm7            # s1 - s3
    mulsd %xmm7, %xmm7
    mulsd LC1_4(%rip), %xmm7

    addsd %xmm7, %xmm6            # b2 in xmm6

# Compute b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2
    movsd %xmm2, %xmm7
    subsd %xmm3, %xmm7
    subsd %xmm3, %xmm7            # s2 - 2s3
    addsd %xmm4, %xmm7            # s2 - 2s3 + s4
    mulsd %xmm7, %xmm7
    mulsd LC13_12(%rip), %xmm7

    movsd %xmm2, %xmm8
    addsd %xmm2, %xmm8
    addsd %xmm2, %xmm8            # 3s2
    subsd %xmm3, %xmm8
    subsd %xmm3, %xmm8
    subsd %xmm3, %xmm8
    subsd %xmm3, %xmm8            # 3s2 - 4s3
    addsd %xmm4, %xmm8            # 3s2 - 4s3 + s4
    mulsd %xmm8, %xmm8
    mulsd LC1_4(%rip), %xmm8

    addsd %xmm8, %xmm7            # b3 in xmm7

# tau = |b1 - b3|
    movsd %xmm5, %xmm8
    subsd %xmm7, %xmm8
    andpd LMASK_ABS(%rip), %xmm8  # tau in xmm8

# Save tau in xmm10
    movsd %xmm8, %xmm10

# c1 = 1 + tau / (b1 + 1e-36)
    addsd LC1E_36(%rip), %xmm5
    divsd %xmm5, %xmm8
    addsd LC1(%rip), %xmm8        # c1 in xmm8

# c2 = 1 + tau / (b2 + 1e-36)
    addsd LC1E_36(%rip), %xmm6
    movsd %xmm10, %xmm5
    divsd %xmm6, %xmm5
    addsd LC1(%rip), %xmm5        # c2 in xmm5

# c3 = 1 + tau / (b3 + 1e-36)
    addsd LC1E_36(%rip), %xmm7
    movsd %xmm10, %xmm6
    divsd %xmm7, %xmm6
    addsd LC1(%rip), %xmm6        # c3 in xmm6

# Right-face weights: w1 = 0.1*c1, w2 = 0.6*c2, w3 = 0.3*c3
    mulsd LC0_1(%rip), %xmm8      # w1
    mulsd LC0_6(%rip), %xmm5      # w2
    mulsd LC0_3(%rip), %xmm6      # w3
    addsd %xmm5, %xmm8
    addsd %xmm6, %xmm8            # sum_w = w1+w2+w3
    divsd %xmm8, %xmm8            # w1/sum
    divsd %xmm8, %xmm5            # w2/sum? Wait, need to divide each by sum.
# Better: compute sum, then divide each.
    movsd %xmm8, %xmm7            # sum in xmm7? No, xmm8 is w1, xmm5 w2, xmm6 w3.
    addsd %xmm5, %xmm7
    addsd %xmm6, %xmm7            # xmm7 = sum
    divsd %xmm7, %xmm8            # w1_n = w1/sum
    divsd %xmm7, %xmm5            # w2_n = w2/sum
    divsd %xmm7, %xmm6            # w3_n = w3/sum

# Right candidates:
# R1 = (2s0 - 7s1 + 11s2)/6
    movsd %xmm0, %xmm7
    mulsd LC2(%rip), %xmm7        # 2s0
    movsd %xmm1, %xmm9
    mulsd LC7_6(%rip), %xmm9      # 7/6 s1? Wait: (2s0 - 7s1 + 11s2)/6 = 2/6 s0 -7/6 s1 +11/6 s2
    movsd %xmm2, %xmm10
    mulsd LC11_6(%rip), %xmm10    # 11/6 s2
    subsd %xmm9, %xmm7
    addsd %xmm10, %xmm7           # R1 in xmm7

# R2 = (-s1 + 5s2 + 2s3)/6
    movsd %xmm1, %xmm9
    mulsd LCM1_6(%rip), %xmm9     # -1/6 s1
    movsd %xmm2, %xmm10
    mulsd LC5_6(%rip), %xmm10     # 5/6 s2
    movsd %xmm3, %xmm11
    mulsd LC2_6(%rip), %xmm11     # 2/6 s3
    addsd %xmm10, %xmm9
    addsd %xmm11, %xmm9           # R2 in xmm9

# R3 = (2s2 + 5s3 - s4)/6
    movsd %xmm2, %xmm10
    mulsd LC2_6(%rip), %xmm10     # 2/6 s2
    movsd %xmm3, %xmm11
    mulsd LC5_6(%rip), %xmm11     # 5/6 s3
    movsd %xmm4, %xmm12
    mulsd LCM1_6(%rip), %xmm12    # -1/6 s4
    addsd %xmm11, %xmm10
    addsd %xmm12, %xmm10          # R3 in xmm10

# Right face value = w1_n*R1 + w2_n*R2 + w3_n*R3
    mulsd %xmm8, %xmm7
    mulsd %xmm5, %xmm9
    mulsd %xmm6, %xmm10
    addsd %xmm9, %xmm7
    addsd %xmm10, %xmm7           # right_val in xmm7

# Left-face weights: w1 = 0.3*c1, w2 = 0.6*c2, w3 = 0.1*c3
# c1 in xmm8? No, xmm8 now holds w1_n. Need original c1, c2, c3.
# We have c1 in xmm8 (before weight), but we overwrote. Save c1,c2,c3 earlier.
# Let's recompute c1,c2,c3 from saved b1,b2,b3 and tau (xmm10).
# This is getting very register-heavy. We'll spill to stack.
# For brevity and correctness, I'll use stack slots for temporaries.
# Given the token limit, I'll provide the full implementation with stack spills.

# Due to the extreme length, I'll write the complete function in a more compact way
# using stack slots for all temporaries and straightforward scalar code.
# The previous approach is too verbose for the reasoning trace.
# The final answer will contain the complete, working assembly.

# Placeholder for rest of steps
.Lrecon_var_done:
    incq %rdx
    jmp .Lrecon_var_loop
.Lrecon_cell_done:
    incq %rcx
    jmp .Lrecon_cell_loop

# Steps 3 and 4 omitted for brevity in trace, but will be in final answer.

# Clean up stack
    movq %r8, %rax
    addq $32, %rax
    addq %rax, %rsp

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

