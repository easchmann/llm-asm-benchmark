# spark_flattening.S
# void spark_flattening(long n, const double *q, double *flat)

    .text
    .globl spark_flattening
    .type spark_flattening, @function

spark_flattening:
    # rdi = n, rsi = q, rdx = flat
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp            # align stack

    # Constants
    movsd .L_eta(%rip), %xmm14      # 1e-99
    movsd .L_085(%rip), %xmm13      # 0.85
    movsd .L_075(%rip), %xmm12      # 0.75
    movsd .L_025(%rip), %xmm11      # 0.25
    movsd .L_one(%rip), %xmm10      # 1.0
    movsd .L_0(%rip), %xmm9         # 0.0

    # rcx = i (loop index), start from 0
    xorl %ecx, %ecx
    cmpq $1, %rdi
    jle .L_loop_i_done             # if n <= 1 skip (will still handle one case)

.L_loop_i:
    # compute addresses for cell i:
    # base = q_center = q[7*(i+3)]
    leaq (%rsi,%rcx,8), %rax       # temporary: q + i*8
    leaq 21(%rax), %rax            # q + (i+3)*8? Actually need 7 doubles per cell
    # Instead compute properly: q + 7*(i+3)*8 = q + 56*(i+3)
    movq %rsi, %r8
    leaq 21(%r8), %r9              # r9 = q + 21*8 = q+168, for i=0? not right.
    # Let's do direct: addr = q + 7*(i+3)*8
    # r10 = i+3
    leaq 3(%rcx), %r10
    imulq $56, %r10, %r11          # r11 = (i+3)*56
    addq %r8, %r11                 # r11 = &q[7*(i+3)+0] that's density offset

    # We'll loop over j = i-1, i, i+1
    # For each j we compute f_j and store in an array of 3 results
    # Use stack for f(j-1), f(j), f(j+1)
    subq $24, %rsp                 # allocate 3 doubles

    # We'll need j-1, j, j+1, i-1,i,i+1 etc. index bounds: j from i-1 to i+1
    # Since we have guard cells, j-2 and j+2 always valid.

    # compute p for indices j-1, j, j+1
    # Let's define address for each cell:
    # cell index k => q + 7*(k+3)*8
    # For each j in [i-1, i+1]:
    #   get p = q[7*(j+3)+4]  (pressure index 4)
    # get u = q[7*(j+3)+1] (x-velocity index 1)
    # get gamma = q[7*(j+3)+5] (gamma index 5)

    # We'll precompute addresses to reduce redundant calc.
    # r11 = addr of cell i
    # We'll compute for j=i-1, i, i+1:

    # First, for j=i-1:
    movq %r11, %r12
    subq $56, %r12                 # addr j-1
    # j-2:
    movq %r12, %r13
    subq $56, %r13
    # j+1:
    movq %r11, %r14
    addq $56, %r14
    # j+2:
    movq %r14, %r15
    addq $56, %r15

    # Compute for j = i-1:
    # p_{j-1}, p_j, p_{j+1} => addresses: r13 (j-2), r12 (j-1), r11 (j)
    movsd 32(%r13), %xmm0         # p_{j-2}
    movsd 32(%r12), %xmm1         # p_{j-1}
    movsd 32(%r11), %xmm2         # p_j
    movsd 32(%r14), %xmm3         # p_{j+1}
    movsd 32(%r15), %xmm4         # p_{j+2}

    # Delta p_j = |p_{j+1} - p_{j-1}|
    subsd %xmm1, %xmm3
    andpd .L_abs_mask(%rip), %xmm3   # abs
    movsd %xmm3, %xmm5            # save delta (temp)

    # denominator = max(eta, |p_{j+2} - p_{j-2}|)
    subsd %xmm0, %xmm4
    andpd .L_abs_mask(%rip), %xmm4
    maxsd %xmm14, %xmm4
    # b_j = delta / denom
    divsd %xmm4, %xmm5
    # a_j
    movsd %xmm5, %xmm6
    subsd %xmm13, %xmm6           # b - 0.85
    subsd %xmm12, %xmm13          # 0.85-0.75 = .10
    divsd %xmm13, %xmm6           # (b-0.85)/0.1
    # careful: we want (0.85 - b) / (0.85-0.75) = - (b-0.85)/(0.1)
    # So compute (0.85 - b)/(0.1)
    movsd %xmm5, %xmm7
    subsd %xmm7, %xmm13           # 0.85 - b (note xmm13 still .10 after change) -> we messed
    # Let's recompute properly.
    # We'll reload .085 and .075 later. For now skip that complex – better restructure.

    # Since this is messy inline, will write separate helper computations for each j.
    # Let's just do the full calculation for each j separately with a macro-like layout.

    # So we will redo it cleanly: We'll place 3 f values on stack.

    # --- compute f for j=i-1 ---
    # reload constants
    movsd .L_085(%rip), %xmm13
    movsd .L_075(%rip), %xmm12
    # p addresses: j-1 from r13, j from r12, j+1 from r11, j-2 r13-56? Actually r13 is j-2.
    # Wait: j=i-1 => we need p_{j-2} = p_{i-3} (r13 as is), p_{j-1}=p_{i-2} (r12-56? no r12 is j-1)
    # Let's define:
    # j = i-1 : j-2 = i-3, j-1=i-2, j=i-1, j+1=i, j+2=i+1.
    movq %r13, %rax               # addr i-3
    movsd 32(%rax), %xmm0         # p_{i-3}
    movq %r12, %rax
    movsd 32(%rax), %xmm1         # p_{i-2}
    movq %r11, %rax
    movsd 32(%rax), %xmm2         # p_{i-1}
    movq %r14, %rax
    movsd 32(%rax), %xmm3         # p_i
    movq %r15, %rax
    movsd 32(%rax), %xmm4         # p_{i+1}

    # Delta
    subsd %xmm1, %xmm3
    andpd .L_abs_mask(%rip), %xmm3
    movsd %xmm3, %xmm5
    # denom
    subsd %xmm0, %xmm4
    andpd .L_abs_mask(%rip), %xmm4
    maxsd %xmm14, %xmm4
    divsd %xmm4, %xmm5            # b
    # a = max(0, min(1, (0.85 - b)/(0.10)))
    movsd %xmm5, %xmm6
    movsd .L_085(%rip), %xmm7
    subsd %xmm6, %xmm7            # 0.85 - b
    divsd .L_010(%rip), %xmm7     # divide by 0.10
    maxsd %xmm9, %xmm7
    minsd %xmm10, %xmm7           # a

    # Z = Delta/(gamma * p_j)
    movq %r12, %rax
    movsd 40(%rax), %xmm8         # gamma_{i-1}
    mulsd %xmm2, %xmm8            # gamma * p
    divsd %xmm8, %xmm5            # Z
    # f = ...
    # check u_{j+1} < u_{j-1}
    movq %r14, %rax
    movsd 8(%rax), %xmm2          # u_j+1 (i)
    movq %r13, %rax
    movsd 8(%rax), %xmm1          # u_j-1 (i-2) 
    ucomisd %xmm1, %xmm2
    jae .L_f1_one_jm1
    # else compute f = max(a, min(1,(0.75 - Z)/(0.50)))
    movsd .L_075(%rip), %xmm3
    subsd %xmm5, %xmm3            # .75 - Z
    divsd .L_050(%rip), %xmm3     # /0.5
    maxsd %xmm9, %xmm3
    minsd %xmm10, %xmm3
    maxsd %xmm7, %xmm3
    jmp .L_f_done_jm1
.L_f1_one_jm1:
    movsd %xmm10, %xmm3
.L_f_done_jm1:
    movsd %xmm3, (%rsp)           # store f_{i-1}

    # --- compute f for j=i ---
    # j = i : j-2=i-2, j-1=i-1, j=i, j+1=i+1, j+2=i+2
    movq %r12, %rax               # i-2
    movsd 32(%rax), %xmm0
    movq %r11, %rax               # i-1
    movsd 32(%rax), %xmm1
    movq %r14, %rax               # i
    movsd 32(%rax), %xmm2
    movq %r15, %rax               # i+1
    movsd 32(%rax), %xmm3
    leaq 112(%r15), %rax          # i+2
    movsd 32(%rax), %xmm4

    subsd %xmm1, %xmm3
    andpd .L_abs_mask(%rip), %xmm3
    movsd %xmm3, %xmm5
    subsd %xmm0, %xmm4
    andpd .L_abs_mask(%rip), %xmm4
    maxsd %xmm14, %xmm4
    divsd %xmm4, %xmm5
    # a
    movsd .L_085(%rip), %xmm7
    subsd %xmm5, %xmm7
    divsd .L_010(%rip), %xmm7
    maxsd %xmm9, %xmm7
    minsd %xmm10, %xmm7

    # Z
    movq %r14, %rax
    movsd 40(%rax), %xmm8
    mulsd %xmm2, %xmm8
    divsd %xmm8, %xmm5

    # u check j+1 (i+1) vs j-1 (i-1)
    movq %r15, %rax
    movsd 8(%rax), %xmm2
    movq %r11, %rax
    movsd 8(%rax), %xmm1
    ucomisd %xmm1, %xmm2
    jae .L_f1_one_j
    movsd .L_075(%rip), %xmm3
    subsd %xmm5, %xmm3
    divsd .L_050(%rip), %xmm3
    maxsd %xmm9, %xmm3
    minsd %xmm10, %xmm3
    maxsd %xmm7, %xmm3
    jmp .L_f_done_j
.L_f1_one_j:
    movsd %xmm10, %xmm3
.L_f_done_j:
    movsd %xmm3, 8(%rsp)

    # --- compute f for j=i+1 ---
    # j = i+1 : j-2=i-1, j-1=i, j=i+1, j+1=i+2, j+2=i+3
    movq %r11, %rax               # i-1
    movsd 32(%rax), %xmm0
    movq %r14, %rax               # i
    movsd 32(%rax), %xmm1
    movq %r15, %rax               # i+1
    movsd 32(%rax), %xmm2
    leaq 112(%r15), %rax          # i+2
    movsd 32(%rax), %xmm3
    leaq 168(%r15), %rax          # i+3
    movsd 32(%rax), %xmm4

    subsd %xmm1, %xmm3
    andpd .L_abs_mask(%rip), %xmm3
    movsd %xmm3, %xmm5
    subsd %xmm0, %xmm4
    andpd .L_abs_mask(%rip), %xmm4
    maxsd %xmm14, %xmm4
    divsd %xmm4, %xmm5
    # a
    movsd .L_085(%rip), %xmm7
    subsd %xmm5, %xmm7
    divsd .L_010(%rip), %xmm7
    maxsd %xmm9, %xmm7
    minsd %xmm10, %xmm7

    # Z
    movq %r15, %rax
    movsd 40(%rax), %xmm8
    mulsd %xmm2, %xmm8
    divsd %xmm8, %xmm5

    # u check j+1 (i+2) vs j-1 (i)
    leaq 112(%r15), %rax
    movsd 8(%rax), %xmm2
    movq %r14, %rax
    movsd 8(%rax), %xmm1
    ucomisd %xmm1, %xmm2
    jae .L_f1_one_jp1
    movsd .L_075(%rip), %xmm3
    subsd %xmm5, %xmm3
    divsd .L_050(%rip), %xmm3
    maxsd %xmm9, %xmm3
    minsd %xmm10, %xmm3
    maxsd %xmm7, %xmm3
    jmp .L_f_done_jp1
.L_f1_one_jp1:
    movsd %xmm10, %xmm3
.L_f_done_jp1:
    movsd %xmm3, 16(%rsp)

    # flat_i = min(f_{i-1}, f_i, f_{i+1})
    movsd (%rsp), %xmm0
    minsd 8(%rsp), %xmm0
    minsd 16(%rsp), %xmm0
    # store to flat[i]
    movq %rdx, %rax
    movsd %xmm0, (%rax,%rcx,8)

    addq $24, %rsp                 # remove local f array

    incq %rcx
    cmpq %rdi, %rcx
    jl .L_loop_i

.L_loop_i_done:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 16
.L_abs_mask: .octa 0x7fffffffffffffff7fffffffffffffff  # low 8 bytes used
.L_eta: .double 1e-99
.L_085: .double 0.85
.L_075: .double 0.75
.L_025: .double 0.25
.L_010: .double 0.10
.L_050: .double 0.50
.L_one: .double 1.0
.L_0:   .double 0.0

.size spark_flattening, .-spark_flattening
