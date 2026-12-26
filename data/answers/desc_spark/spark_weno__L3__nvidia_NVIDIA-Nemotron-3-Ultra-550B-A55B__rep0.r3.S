.section .rodata
.align 16
const_13_12:    .double 1.08333333333333333333   # 13/12
const_1_4:      .double 0.25
const_1e_36:    .double 1e-36
const_0_1:      .double 0.1
const_0_6:      .double 0.6
const_0_3:      .double 0.3
const_1_6:      .double 0.16666666666666666667   # 1/6
const_2:        .double 2.0
const_3:        .double 3.0
const_4:        .double 4.0
const_5:        .double 5.0
const_7:        .double 7.0
const_11:       .double 11.0
const_1:        .double 1.0
const_0:        .double 0.0
const_neg1:     .double -1.0
abs_mask:       .quad 0x7fffffffffffffff, 0x7fffffffffffffff  # for absolute value

.text
.align 16
.globl spark_weno
.type spark_weno, @function
spark_weno:
    # Stack frame layout (total 384 bytes, 16-byte aligned):
    # 0-7:     saved rbx
    # 8-15:    saved r12
    # 16-23:   saved r13
    # 24-31:   saved r14
    # 32-39:   saved r15
    # 40-55:   saved xmm6
    # 56-71:   saved xmm7
    # 72-87:   saved xmm8
    # 88-103:  saved xmm9
    # 104-119: saved xmm10
    # 120-135: saved xmm11
    # 136-151: saved xmm12
    # 152-167: saved xmm13
    # 168-183: saved xmm14
    # 184-199: saved xmm15
    # 200-207: n
    # 208-215: q
    # 216-223: flat
    # 224-231: qm
    # 232-239: qp
    # 240-247: smalldens
    # 248-255: smallpres
    # 256-263: flat_i (current flat value)
    # 264-375: temp faces[7][2] (left, right) = 7*16=112 bytes
    # 376-383: padding
    sub     $384, %rsp

    # Save callee-saved GPRs
    mov     %rbx, 0(%rsp)
    mov     %r12, 8(%rsp)
    mov     %r13, 16(%rsp)
    mov     %r14, 24(%rsp)
    mov     %r15, 32(%rsp)

    # Save callee-saved XMMs
    movaps  %xmm6,  40(%rsp)
    movaps  %xmm7,  56(%rsp)
    movaps  %xmm8,  72(%rsp)
    movaps  %xmm9,  88(%rsp)
    movaps  %xmm10, 104(%rsp)
    movaps  %xmm11, 120(%rsp)
    movaps  %xmm12, 136(%rsp)
    movaps  %xmm13, 152(%rsp)
    movaps  %xmm14, 168(%rsp)
    movaps  %xmm15, 184(%rsp)

    # Save arguments
    mov     %rdi, 200(%rsp)   # n
    mov     %rsi, 208(%rsp)   # q
    mov     %rdx, 216(%rsp)   # flat
    mov     %rcx, 224(%rsp)   # qm
    mov     %r8,  232(%rsp)   # qp
    movsd   %xmm0, 240(%rsp)  # smalldens
    movsd   %xmm1, 248(%rsp)  # smallpres

    # Outer loop over cells i = 0 .. n-1
    xor     %rdi, %rdi          # i = 0
.loop_i:
    mov     200(%rsp), %rax     # n
    cmp     %rdi, %rax
    jle     .end_loop_i

    # Load base pointers for this cell
    mov     %rdi, %rax
    imul    $56, %rax           # 7*8 = 56 bytes per cell
    mov     208(%rsp), %rsi     # q
    lea     (%rsi,%rax), %rsi   # rsi = q + 56*i (reuse rsi)
    mov     224(%rsp), %rdx     # qm
    lea     (%rdx,%rax), %rdx   # rdx = qm + 56*i
    mov     232(%rsp), %rcx     # qp
    lea     (%rcx,%rax), %rcx   # rcx = qp + 56*i

    # Load flat[i]
    mov     216(%rsp), %rax     # flat
    movsd   (%rax,%rdi,8), %xmm0
    movsd   %xmm0, 256(%rsp)    # store flat_i

    # Inner loop over variables v = 0 .. 6
    xor     %r8, %r8            # v = 0 (use r8 as v index)
.loop_v:
    cmp     $7, %r8
    jge     .end_loop_v

    # Load s0..s4 for variable v
    # q layout: cell stride 56, variable stride 8
    # s0 = q[56*i + 8*v + 0]   = (%rsi,%r8,8)
    # s1 = q[56*i + 8*v + 56]  = 56(%rsi,%r8,8)
    # s2 = q[56*i + 8*v + 112] = 112(%rsi,%r8,8)
    # s3 = q[56*i + 8*v + 168] = 168(%rsi,%r8,8)
    # s4 = q[56*i + 8*v + 224] = 224(%rsi,%r8,8)
    movsd   (%rsi,%r8,8), %xmm0                    # s0
    movsd   56(%rsi,%r8,8), %xmm1                  # s1
    movsd   112(%rsi,%r8,8), %xmm2                 # s2
    movsd   168(%rsi,%r8,8), %xmm3                 # s3
    movsd   224(%rsi,%r8,8), %xmm4                 # s4

    # ---------- Compute b1 ----------
    # t1 = s0 - 2*s1 + s2
    movsd   %xmm1, %xmm5
    addsd   %xmm5, %xmm5            # 2*s1
    movsd   %xmm0, %xmm6
    subsd   %xmm5, %xmm6            # s0 - 2*s1
    addsd   %xmm2, %xmm6            # t1 = s0 - 2*s1 + s2

    # t2 = s0 - 4*s1 + 3*s2
    movsd   %xmm1, %xmm5
    mulsd   const_4(%rip), %xmm5    # 4*s1
    movsd   %xmm0, %xmm7
    subsd   %xmm5, %xmm7            # s0 - 4*s1
    movsd   %xmm2, %xmm5
    mulsd   const_3(%rip), %xmm5    # 3*s2
    addsd   %xmm5, %xmm7            # t2 = s0 - 4*s1 + 3*s2

    # b1 = 13/12 * t1^2 + 1/4 * t2^2
    mulsd   %xmm6, %xmm6            # t1^2
    mulsd   %xmm7, %xmm7            # t2^2
    movsd   const_13_12(%rip), %xmm5
    mulsd   %xmm5, %xmm6
    movsd   const_1_4(%rip), %xmm5
    mulsd   %xmm5, %xmm7
    addsd   %xmm7, %xmm6            # xmm6 = b1
    movsd   %xmm6, %xmm7            # save b1 in xmm7

    # ---------- Compute b2 ----------
    # t1 = s1 - 2*s2 + s3
    movsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm5            # 2*s2
    movsd   %xmm1, %xmm6
    subsd   %xmm5, %xmm6            # s1 - 2*s2
    addsd   %xmm3, %xmm6            # t1 = s1 - 2*s2 + s3

    # t2 = s1 - s3
    movsd   %xmm1, %xmm5
    subsd   %xmm3, %xmm5            # t2 = s1 - s3

    # b2 = 13/12 * t1^2 + 1/4 * t2^2
    mulsd   %xmm6, %xmm6
    mulsd   %xmm5, %xmm5
    movsd   const_13_12(%rip), %xmm8
    mulsd   %xmm8, %xmm6
    movsd   const_1_4(%rip), %xmm8
    mulsd   %xmm8, %xmm5
    addsd   %xmm5, %xmm6            # xmm6 = b2
    movsd   %xmm6, %xmm8            # save b2 in xmm8

    # ---------- Compute b3 ----------
    # t1 = s2 - 2*s3 + s4
    movsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm5            # 2*s3
    movsd   %xmm2, %xmm6
    subsd   %xmm5, %xmm6            # s2 - 2*s3
    addsd   %xmm4, %xmm6            # t1 = s2 - 2*s3 + s4

    # t2 = 3*s2 - 4*s3 + s4
    movsd   %xmm2, %xmm5
    mulsd   const_3(%rip), %xmm5    # 3*s2
    movsd   %xmm3, %xmm9
    mulsd   const_4(%rip), %xmm9    # 4*s3
    subsd   %xmm9, %xmm5            # 3*s2 - 4*s3
    addsd   %xmm4, %xmm5            # t2 = 3*s2 - 4*s3 + s4

    # b3 = 13/12 * t1^2 + 1/4 * t2^2
    mulsd   %xmm6, %xmm6
    mulsd   %xmm5, %xmm5
    movsd   const_13_12(%rip), %xmm9
    mulsd   %xmm9, %xmm6
    movsd   const_1_4(%rip), %xmm9
    mulsd   %xmm9, %xmm5
    addsd   %xmm5, %xmm6            # xmm6 = b3
    movsd   %xmm6, %xmm9            # save b3 in xmm9

    # ---------- tau = |b1 - b3| ----------
    movsd   %xmm7, %xmm10
    subsd   %xmm9, %xmm10
    andpd   abs_mask(%rip), %xmm10  # xmm10 = tau

    # ---------- c1 = 1 + tau/(b1 + 1e-36) ----------
    movsd   %xmm7, %xmm11           # b1
    addsd   const_1e_36(%rip), %xmm11
    movsd   %xmm10, %xmm12          # tau
    divsd   %xmm11, %xmm12
    addsd   const_1(%rip), %xmm12
    movsd   %xmm12, %xmm11          # xmm11 = c1

    # ---------- c2 = 1 + tau/(b2 + 1e-36) ----------
    movsd   %xmm8, %xmm12           # b2
    addsd   const_1e_36(%rip), %xmm12
    movsd   %xmm10, %xmm13          # tau
    divsd   %xmm12, %xmm13
    addsd   const_1(%rip), %xmm13
    movsd   %xmm13, %xmm12          # xmm12 = c2

    # ---------- c3 = 1 + tau/(b3 + 1e-36) ----------
    movsd   %xmm9, %xmm13           # b3
    addsd   const_1e_36(%rip), %xmm13
    movsd   %xmm10, %xmm14          # tau
    divsd   %xmm13, %xmm14
    addsd   const_1(%rip), %xmm14
    movsd   %xmm14, %xmm13          # xmm13 = c3

    # ---------- Right face weights ----------
    # w1 = 0.1*c1, w2 = 0.6*c2, w3 = 0.3*c3
    movsd   const_0_1(%rip), %xmm14
    mulsd   %xmm11, %xmm14          # w1
    movsd   const_0_6(%rip), %xmm15
    mulsd   %xmm12, %xmm15          # w2
    movsd   const_0_3(%rip), %xmm5
    mulsd   %xmm13, %xmm5           # w3

    # sum = w1+w2+w3
    movsd   %xmm14, %xmm6
    addsd   %xmm15, %xmm6
    addsd   %xmm5, %xmm6            # sum

    # normalize
    divsd   %xmm6, %xmm14           # w1
    divsd   %xmm6, %xmm15           # w2
    divsd   %xmm6, %xmm5            # w3

    # ---------- Right face candidates ----------
    # r1 = (2*s0 - 7*s1 + 11*s2)/6
    movsd   %xmm0, %xmm6
    addsd   %xmm6, %xmm6            # 2*s0
    movsd   %xmm1, %xmm7
    mulsd   const_7(%rip), %xmm7    # 7*s1
    subsd   %xmm7, %xmm6
    movsd   %xmm2, %xmm7
    mulsd   const_11(%rip), %xmm7   # 11*s2
    addsd   %xmm7, %xmm6
    mulsd   const_1_6(%rip), %xmm6  # r1
    mulsd   %xmm14, %xmm6           # w1*r1
    movsd   %xmm6, %xmm7            # right_val = w1*r1

    # r2 = (-s1 + 5*s2 + 2*s3)/6
    movsd   %xmm1, %xmm6
    mulsd   const_neg1(%rip), %xmm6 # -s1
    movsd   %xmm2, %xmm8
    mulsd   const_5(%rip), %xmm8    # 5*s2
    addsd   %xmm8, %xmm6
    movsd   %xmm3, %xmm8
    addsd   %xmm8, %xmm8            # 2*s3
    addsd   %xmm8, %xmm6
    mulsd   const_1_6(%rip), %xmm6  # r2
    mulsd   %xmm15, %xmm6           # w2*r2
    addsd   %xmm6, %xmm7            # right_val += w2*r2

    # r3 = (2*s2 + 5*s3 - s4)/6
    movsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm6            # 2*s2
    movsd   %xmm3, %xmm8
    mulsd   const_5(%rip), %xmm8    # 5*s3
    addsd   %xmm8, %xmm6
    movsd   %xmm4, %xmm8
    mulsd   const_neg1(%rip), %xmm8 # -s4
    addsd   %xmm8, %xmm6
    mulsd   const_1_6(%rip), %xmm6  # r3
    mulsd   %xmm5, %xmm6            # w3*r3
    addsd   %xmm6, %xmm7            # right_val += w3*r3

    # right_val now in xmm7

    # ---------- Mix right face with flat ----------
    movsd   256(%rsp), %xmm6        # flat_i
    movsd   %xmm6, %xmm8
    subsd   const_1(%rip), %xmm8    # flat_i - 1
    mulsd   %xmm2, %xmm8            # (flat_i-1)*s2
    mulsd   %xmm7, %xmm6            # flat_i * right_val
    subsd   %xmm8, %xmm6            # flat_i*right + (1-flat_i)*s2
    movsd   %xmm6, %xmm7            # xmm7 = right face after mix

    # ---------- Left face weights ----------
    # w1 = 0.3*c1, w2 = 0.6*c2, w3 = 0.1*c3
    movsd   const_0_3(%rip), %xmm6
    mulsd   %xmm11, %xmm6           # w1_left
    movsd   const_0_6(%rip), %xmm8
    mulsd   %xmm12, %xmm8           # w2_left
    movsd   const_0_1(%rip), %xmm9
    mulsd   %xmm13, %xmm9           # w3_left

    # sum
    movsd   %xmm6, %xmm10
    addsd   %xmm8, %xmm10
    addsd   %xmm9, %xmm10

    # normalize
    divsd   %xmm10, %xmm6
    divsd   %xmm10, %xmm8
    divsd   %xmm10, %xmm9

    # ---------- Left face candidates ----------
    # l1 = (-s0 + 5*s1 + 2*s2)/6
    movsd   %xmm0, %xmm10
    mulsd   const_neg1(%rip), %xmm10 # -s0
    movsd   %xmm1, %xmm11
    mulsd   const_5(%rip), %xmm11    # 5*s1
    addsd   %xmm11, %xmm10
    movsd   %xmm2, %xmm11
    addsd   %xmm11, %xmm11           # 2*s2
    addsd   %xmm11, %xmm10
    mulsd   const_1_6(%rip), %xmm10  # l1
    mulsd   %xmm6, %xmm10            # w1_left * l1
    movsd   %xmm10, %xmm14           # left_val = w1*l1

    # l2 = (2*s1 + 5*s2 - s3)/6
    movsd   %xmm1, %xmm10
    addsd   %xmm10, %xmm10           # 2*s1
    movsd   %xmm2, %xmm11
    mulsd   const_5(%rip), %xmm11    # 5*s2
    addsd   %xmm11, %xmm10
    movsd   %xmm3, %xmm11
    mulsd   const_neg1(%rip), %xmm11 # -s3
    addsd   %xmm11, %xmm10
    mulsd   const_1_6(%rip), %xmm10  # l2
    mulsd   %xmm8, %xmm10            # w2_left * l2
    addsd   %xmm10, %xmm14           # left_val += w2*l2

    # l3 = (11*s2 - 7*s3 + 2*s4)/6
    movsd   %xmm2, %xmm10
    mulsd   const_11(%rip), %xmm10   # 11*s2
    movsd   %xmm3, %xmm11
    mulsd   const_7(%rip), %xmm11    # 7*s3
    subsd   %xmm11, %xmm10
    movsd   %xmm4, %xmm11
    addsd   %xmm11, %xmm11           # 2*s4
    addsd   %xmm11, %xmm10
    mulsd   const_1_6(%rip), %xmm10  # l3
    mulsd   %xmm9, %xmm10            # w3_left * l3
    addsd   %xmm10, %xmm14           # left_val += w3*l3

    # left_val now in xmm14

    # ---------- Mix left face with flat ----------
    movsd   256(%rsp), %xmm10       # flat_i
    movsd   %xmm10, %xmm11
    subsd   const_1(%rip), %xmm11    # flat_i - 1
    mulsd   %xmm2, %xmm11            # (flat_i-1)*s2
    mulsd   %xmm14, %xmm10           # flat_i * left_val
    subsd   %xmm11, %xmm10           # flat_i*left + (1-flat_i)*s2
    movsd   %xmm10, %xmm14           # xmm14 = left face after mix

    # ---------- Check (right - s2)*(s2 - left) <= 0 ----------
    movsd   %xmm7, %xmm10
    subsd   %xmm2, %xmm10            # right - s2
    movsd   %xmm2, %xmm11
    subsd   %xmm14, %xmm11           # s2 - left
    mulsd   %xmm11, %xmm10           # product
    ucomisd const_0(%rip), %xmm10
    jbe     .set_to_s2               # if product <= 0
    jmp     .after_check
.set_to_s2:
    movsd   %xmm2, %xmm7            # right = s2
    movsd   %xmm2, %xmm14           # left = s2
.after_check:

    # Store left and right to temp array (stride 16 bytes per variable)
    # temp base at 264(%rsp), each variable gets 16 bytes (left at +0, right at +8)
    mov     %r8, %rax
    shl     $4, %rax                 # rax = v * 16
    movsd   %xmm14, 264(%rsp,%rax)   # left
    movsd   %xmm7,  272(%rsp,%rax)   # right

    inc     %r8
    jmp     .loop_v

.end_loop_v:

    # ---------- Apply density and pressure floors ----------
    # smalldens at 240(%rsp), smallpres at 248(%rsp)
    # Density is variable 0: left at 264(%rsp), right at 272(%rsp)
    movsd   240(%rsp), %xmm0        # smalldens
    movsd   264(%rsp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, 264(%rsp)
    movsd   272(%rsp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, 272(%rsp)

    # Pressure is variable 4: left at 264+64=328, right at 336
    movsd   248(%rsp), %xmm0        # smallpres
    movsd   328(%rsp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, 328(%rsp)
    movsd   336(%rsp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, 336(%rsp)

    # ---------- Store to qm and qp ----------
    # qm base in rdx, qp base in rcx
    movsd   264(%rsp), %xmm0
    movsd   %xmm0, (%rdx)
    movsd   272(%rsp), %xmm0
    movsd   %xmm0, (%rcx)

    movsd   280(%rsp), %xmm0
    movsd   %xmm0, 8(%rdx)
    movsd   288(%rsp), %xmm0
    movsd   %xmm0, 8(%rcx)

    movsd   296(%rsp), %xmm0
    movsd   %xmm0, 16(%rdx)
    movsd   304(%rsp), %xmm0
    movsd   %xmm0, 16(%rcx)

    movsd   312(%rsp), %xmm0
    movsd   %xmm0, 24(%rdx)
    movsd   320(%rsp), %xmm0
    movsd   %xmm0, 24(%rcx)

    movsd   328(%rsp), %xmm0
    movsd   %xmm0, 32(%rdx)
    movsd   336(%rsp), %xmm0
    movsd   %xmm0, 32(%rcx)

    movsd   344(%rsp), %xmm0
    movsd   %xmm0, 40(%rdx)
    movsd   352(%rsp), %xmm0
    movsd   %xmm0, 40(%rcx)

    movsd   360(%rsp), %xmm0
    movsd   %xmm0, 48(%rdx)
    movsd   368(%rsp), %xmm0
    movsd   %xmm0, 48(%rcx)

    # Next cell
    inc     %rdi
    jmp     .loop_i

.end_loop_i:

    # Restore callee-saved XMMs
    movaps  40(%rsp),  %xmm6
    movaps  56(%rsp),  %xmm7
    movaps  72(%rsp),  %xmm8
    movaps  88(%rsp),  %xmm9
    movaps  104(%rsp), %xmm10
    movaps  120(%rsp), %xmm11
    movaps  136(%rsp), %xmm12
    movaps  152(%rsp), %xmm13
    movaps  168(%rsp), %xmm14
    movaps  184(%rsp), %xmm15

    # Restore callee-saved GPRs
    mov     0(%rsp), %rbx
    mov     8(%rsp), %r12
    mov     16(%rsp), %r13
    mov     24(%rsp), %r14
    mov     32(%rsp), %r15

    # Epilogue
    add     $384, %rsp
    ret

.size spark_weno, .-spark_weno
