.text
.globl ni_flattening
.type ni_flattening, @function

ni_flattening:
    # Function signature: void ni_flattening(long n, const double *q, double *flat)
    # Arguments: 
    #   rdi = n (long)
    #   rsi = q (const double*)
    #   rdx = flat (double*)

    # Save callee-saved registers we plan to use
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $40, %rsp   # align stack to 16 bytes for possible movaps

    # We'll use these registers as constants:
    # r8  = base pointer for q
    # r9  = base pointer for flat
    # r10 = loop counter (i)
    # r11 = n

    movq %rdi, %r11       # n
    movq %rsi, %r8        # q
    movq %rdx, %r9        # flat

    # Precompute constants for quick comparisons
    # We'll use xmm15 for 1.0, xmm14 for 0.85, xmm13 for 0.10, xmm12 for 0.75, xmm11 for 0.50, xmm10 for 1e-99
    movsd .LC0(%rip), %xmm15   # 1.0
    movsd .LC1(%rip), %xmm14   # 0.85
    movsd .LC2(%rip), %xmm13   # 0.10
    movsd .LC3(%rip), %xmm12   # 0.75
    movsd .LC4(%rip), %xmm11   # 0.50
    movsd .LC5(%rip), %xmm10   # 1e-99

    # Check if n <= 0, return early
    testq %r11, %r11
    jle .Lend

    # Loop counter starts at 0
    xorl %r10d, %r10d

.Lloop:
    # Compute addresses:
    # q[7*(i-2+2)+...] etc.  We can compute index manually:
    # For cell i: q_offset = 7*(i+2)
    # p1 = Q(i+1) = 7*(i+3) + PRES
    # p_m1= Q(i-1) = 7*(i+1) + PRES
    movq %r10, %rax           # i
    addq $3, %rax             # i+3
    imulq $7, %rax            # 7*(i+3)
    movsd (%r8,%rax,8), %xmm0 # Q(i+1, PRES) (pressure at i+1)
    movq %r10, %rax
    addq $1, %rax             # i+1
    imulq $7, %rax
    movsd (%r8,%rax,8), %xmm1 # Q(i-1, PRES)
    subsd %xmm1, %xmm0        # dp = Q(i+1) - Q(i-1)
    movapd %xmm0, %xmm0
    andpd .Lmask(%rip), %xmm0 # absolute value: clear sign
    movapd %xmm0, %xmm0       # dp = |dp|

    # dp2 = Q(i+2) - Q(i-2)
    movq %r10, %rax
    addq $4, %rax             # i+4
    imulq $7, %rax
    movsd (%r8,%rax,8), %xmm2 # Q(i+2, PRES)
    movq %r10, %rax
    subq $0, %rax             # i-2
    imulq $7, %rax
    movsd (%r8,%rax,8), %xmm3 # Q(i-2, PRES)
    subsd %xmm3, %xmm2        # dp2 = Q(i+2) - Q(i-2)
    andpd .Lmask(%rip), %xmm2 # dp2 = |dp2|

    # b = dp / (max(dp2, 1e-99))
    maxsd %xmm10, %xmm2       # dp2 = max(dp2, 1e-99)
    divsd %xmm2, %xmm0        # b = dp / dp2

    # z = dp / (Q(i, GAMC) * Q(i, PRES))
    movq %r10, %rax
    addq $2, %rax             # i+2
    imulq $7, %rax
    movsd (%r8,%rax,8), %xmm4 # Q(i, GAMC)
    movsd (%r8,%rax,8), %xmm5 # Q(i, PRES)  -- but we need PRES index
    # Actually PRES is 4 (0-based), GAMC is 5
    # Let's reload properly:
    movq %r10, %rax
    addq $2, %rax
    imulq $7, %rax
    # Q(i, GAMC) = q[7*(i+2)+5]
    movsd 40(%r8,%rax,8), %xmm4 # GAMC index 5
    movsd 32(%r8,%rax,8), %xmm5 # PRES index 4
    mulsd %xmm5, %xmm4        # tmp = GAMC * PRES
    divsd %xmm4, %xmm0        # z = dp / tmp

    # a = (0.85 - b) / 0.10
    movapd %xmm14, %xmm1
    subsd %xmm0, %xmm1        # 0.85 - b
    divsd %xmm13, %xmm1       # a = (0.85 - b)/0.10
    # clamp a to [0,1]
    minsd %xmm15, %xmm1       # a = min(a,1.0)
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm1        # a = max(a,0.0)

    # f = 1.0
    movapd %xmm15, %xmm6      # f = 1.0

    # if (Q(i+1, VELX) < Q(i, VELX))
    movq %r10, %rax
    addq $3, %rax             # i+1 --> actually i+1 cell means index i+1, so offset (i+1)+2 = i+3
    imulq $7, %rax
    movsd 8(%r8,%rax,8), %xmm7 # Q(i+1, VELX)  (index 1)
    movq %r10, %rax
    addq $2, %rax             # i
    imulq $7, %rax
    movsd 8(%r8,%rax,8), %xmm8 # Q(i, VELX)
    comisd %xmm8, %xmm7
    jae .Lno_velocity_change

    # fz = (0.75 - z) / 0.50
    movapd %xmm12, %xmm9
    subsd %xmm0, %xmm9        # 0.75 - z
    divsd %xmm11, %xmm9       # fz
    minsd %xmm15, %xmm9       # min(fz,1.0)
    # f = max(a, fz)
    maxsd %xmm1, %xmm9        # f = max(a, fz)  -- but spec says f = a > fz ? a : fz, so max works
    movapd %xmm9, %xmm6

.Lno_velocity_change:
    # flat[i] = min(f, 1.0)
    minsd %xmm15, %xmm6
    movsd %xmm6, (%r9,%r10,8)

    # increment loop counter
    incq %r10
    cmpq %r11, %r10
    jl .Lloop

.Lend:
    addq $40, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 8
.LC0: .double 1.0
.LC1: .double 0.85
.LC2: .double 0.10
.LC3: .double 0.75
.LC4: .double 0.50
.LC5: .double 1e-99
.Lmask: .quad 0x7fffffffffffffff   # mask to clear sign bit
