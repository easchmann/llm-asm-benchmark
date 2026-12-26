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
    # Standard prologue with frame pointer for alignment
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    # Stack now 16-byte aligned at %rbp
    # Allocate 320 bytes for locals (multiple of 16)
    sub     $320, %rsp

    # Save callee-saved XMM registers at aligned offsets from RBP
    movaps  %xmm6,  -160(%rbp)
    movaps  %xmm7,  -144(%rbp)
    movaps  %xmm8,  -128(%rbp)
    movaps  %xmm9,  -112(%rbp)
    movaps  %xmm10, -96(%rbp)
    movaps  %xmm11, -80(%rbp)
    movaps  %xmm12, -64(%rbp)
    movaps  %xmm13, -48(%rbp)
    movaps  %xmm14, -32(%rbp)
    movaps  %xmm15, -16(%rbp)

    # Save arguments
    mov     %rdi, %rbx          # n
    mov     %rsi, %r12          # q
    mov     %rdx, %r13          # flat
    mov     %r8,  %r14          # qm
    mov     16(%rbp), %r15      # qp (7th arg on stack)
    movsd   %xmm0, -360(%rbp)   # smalldens
    movsd   %xmm1, -352(%rbp)   # smallpres

    # Outer loop over cells i = 0 .. n-1
    xor     %rdi, %rdi          # i = 0
.loop_i:
    cmp     %rdi, %rbx
    jge     .end_loop_i

    # Compute base pointers for this cell
    # q base_i = q + 56*i
    mov     %rdi, %rax
    imul    $56, %rax
    lea     (%r12,%rax), %r10       # r10 = q + 56*i

    # qm base_i = qm + 56*i
    mov     %rdi, %rax
    imul    $56, %rax
    lea     (%r14,%rax), %r11       # r11 = qm + 56*i

    # qp base_i = qp + 56*i
    mov     %rdi, %rax
    imul    $56, %rax
    lea     (%r15,%rax), %r9        # r9 = qp + 56*i

    # Load flat[i]
    movsd   (%r13,%rdi,8), %xmm0
    movsd   %xmm0, -344(%rbp)       # store flat_i

    # Inner loop over variables v = 0 .. 6
    xor     %rsi, %rsi              # v = 0
.loop_v:
    cmp     $7, %rsi
    jge     .end_loop_v

    # Load s0..s4 for variable v
    movsd   (%r10,%rsi,8), %xmm0                    # s0
    movsd   56(%r10,%rsi,8), %xmm1                  # s1
    movsd   112(%r10,%rsi,8), %xmm2                 # s2
    movsd   168(%r10,%rsi,8), %xmm3                 # s3
    movsd   224(%r10,%rsi,8), %xmm4                 # s4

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
    movsd   -344(%rbp), %xmm6       # flat_i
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
    movsd   -344(%rbp), %xmm10      # flat_i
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
    mov     %rsi, %rcx
    shl     $4, %rcx                 # rcx = v * 16
    movsd   %xmm14, -336(%rbp,%rcx)  # left
    movsd   %xmm7,  -328(%rbp,%rcx)  # right

    inc     %rsi
    jmp     .loop_v

.end_loop_v:

    # ---------- Apply density and pressure floors ----------
    # smalldens at -360(%rbp), smallpres at -352(%rbp)
    # Density is variable 0: left at -336(%rbp), right at -328(%rbp)
    movsd   -360(%rbp), %xmm0       # smalldens
    movsd   -336(%rbp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, -336(%rbp)
    movsd   -328(%rbp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, -328(%rbp)

    # Pressure is variable 4: left at -336+64=-272, right at -264
    movsd   -352(%rbp), %xmm0       # smallpres
    movsd   -272(%rbp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, -272(%rbp)
    movsd   -264(%rbp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, -264(%rbp)

    # ---------- Store to qm and qp ----------
    # qm base in r11, qp base in r9
    movsd   -336(%rbp), %xmm0
    movsd   %xmm0, (%r11)
    movsd   -328(%rbp), %xmm0
    movsd   %xmm0, (%r9)

    movsd   -320(%rbp), %xmm0
    movsd   %xmm0, 8(%r11)
    movsd   -312(%rbp), %xmm0
    movsd   %xmm0, 8(%r9)

    movsd   -304(%rbp), %xmm0
    movsd   %xmm0, 16(%r11)
    movsd   -296(%rbp), %xmm0
    movsd   %xmm0, 16(%r9)

    movsd   -288(%rbp), %xmm0
    movsd   %xmm0, 24(%r11)
    movsd   -280(%rbp), %xmm0
    movsd   %xmm0, 24(%r9)

    movsd   -272(%rbp), %xmm0
    movsd   %xmm0, 32(%r11)
    movsd   -264(%rbp), %xmm0
    movsd   %xmm0, 32(%r9)

    movsd   -256(%rbp), %xmm0
    movsd   %xmm0, 40(%r11)
    movsd   -248(%rbp), %xmm0
    movsd   %xmm0, 40(%r9)

    movsd   -240(%rbp), %xmm0
    movsd   %xmm0, 48(%r11)
    movsd   -232(%rbp), %xmm0
    movsd   %xmm0, 48(%r9)

    # Next cell
    inc     %rdi
    jmp     .loop_i

.end_loop_i:

    # Restore xmm6-xmm15
    movaps  -160(%rbp), %xmm6
    movaps  -144(%rbp), %xmm7
    movaps  -128(%rbp), %xmm8
    movaps  -112(%rbp), %xmm9
    movaps  -96(%rbp),  %xmm10
    movaps  -80(%rbp),  %xmm11
    movaps  -64(%rbp),  %xmm12
    movaps  -48(%rbp),  %xmm13
    movaps  -32(%rbp),  %xmm14
    movaps  -16(%rbp),  %xmm15

    # Epilogue
    add     $320, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size spark_weno, .-spark_weno
