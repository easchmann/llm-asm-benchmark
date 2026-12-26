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
    # Prologue: save callee-saved integer registers
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Allocate stack frame:
    # 160 bytes for saving xmm6-xmm15 (10 * 16)
    # 8 bytes smalldens, 8 bytes smallpres, 8 bytes flat_i
    # 112 bytes for temp left/right array (14 doubles)
    # 8 bytes padding to keep 16-byte alignment
    # Total = 160+24+112+8 = 304 bytes
    sub     $304, %rsp

    # Save xmm6-xmm15 (callee-saved)
    movaps  %xmm6,   0(%rsp)
    movaps  %xmm7,  16(%rsp)
    movaps  %xmm8,  32(%rsp)
    movaps  %xmm9,  48(%rsp)
    movaps  %xmm10, 64(%rsp)
    movaps  %xmm11, 80(%rsp)
    movaps  %xmm12, 96(%rsp)
    movaps  %xmm13, 112(%rsp)
    movaps  %xmm14, 128(%rsp)
    movaps  %xmm15, 144(%rsp)

    # Save arguments
    mov     %rdi, %rbx          # n
    mov     %rsi, %r12          # q
    mov     %rdx, %r13          # flat
    mov     %rcx, %r14          # qm
    mov     %r8,  %r15          # qp
    movsd   %xmm0, 160(%rsp)    # smalldens
    movsd   %xmm1, 168(%rsp)    # smallpres

    # Outer loop over cells i = 0 .. n-1
    xor     %rdi, %rdi          # i = 0
.loop_i:
    cmp     %rdi, %rbx
    jge     .end_loop_i

    # Compute base pointers for this cell
    # q base_i = q + 56*i (since 7 doubles * 8 bytes = 56)
    lea     (%r12,%rdi,8), %r10     # r10 = q + 8*i
    lea     (%r10,%rdi,8), %r10     # r10 = q + 16*i? Wait, 56 = 7*8. Better: imul or lea with scale 8? 56 = 8*7. We can do lea (%r12,%rdi,8), %r10 then add %r10, %r10? No.
    # Let's compute 56*i: 56 = 32+16+8. Use lea with scale 8: lea (%r12,%rdi,8), %r10 gives q+8*i. Not 56*i.
    # We'll use imul for simplicity.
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
    movsd   %xmm0, 176(%rsp)        # store flat_i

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
    movsd   176(%rsp), %xmm6        # flat_i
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
    movsd   176(%rsp), %xmm10       # flat_i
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

    # Store left and right to temp array
    # temp layout: [rsp+184] left0, [rsp+192] right0, [rsp+200] left1, ...
    movsd   %xmm14, 184(%rsp,%rsi,16)     # left
    movsd   %xmm7,  192(%rsp,%rsi,16)     # right

    inc     %rsi
    jmp     .loop_v

.end_loop_v:

    # ---------- Apply density and pressure floors ----------
    # smalldens at 160(%rsp), smallpres at 168(%rsp)
    # Density is variable 0: left at 184(%rsp), right at 192(%rsp)
    movsd   160(%rsp), %xmm0        # smalldens
    movsd   184(%rsp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, 184(%rsp)
    movsd   192(%rsp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, 192(%rsp)

    # Pressure is variable 4: left at 184+64=248, right at 256
    movsd   168(%rsp), %xmm0        # smallpres
    movsd   248(%rsp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, 248(%rsp)
    movsd   256(%rsp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, 256(%rsp)

    # ---------- Store to qm and qp ----------
    # qm base in r11, qp base in r9
    # Unroll loop for v=0..6
    movsd   184(%rsp), %xmm0
    movsd   %xmm0, (%r11)
    movsd   192(%rsp), %xmm0
    movsd   %xmm0, (%r9)

    movsd   200(%rsp), %xmm0
    movsd   %xmm0, 8(%r11)
    movsd   208(%rsp), %xmm0
    movsd   %xmm0, 8(%r9)

    movsd   216(%rsp), %xmm0
    movsd   %xmm0, 16(%r11)
    movsd   224(%rsp), %xmm0
    movsd   %xmm0, 16(%r9)

    movsd   232(%rsp), %xmm0
    movsd   %xmm0, 24(%r11)
    movsd   240(%rsp), %xmm0
    movsd   %xmm0, 24(%r9)

    movsd   248(%rsp), %xmm0
    movsd   %xmm0, 32(%r11)
    movsd   256(%rsp), %xmm0
    movsd   %xmm0, 32(%r9)

    movsd   264(%rsp), %xmm0
    movsd   %xmm0, 40(%r11)
    movsd   272(%rsp), %xmm0
    movsd   %xmm0, 40(%r9)

    movsd   280(%rsp), %xmm0
    movsd   %xmm0, 48(%r11)
    movsd   288(%rsp), %xmm0
    movsd   %xmm0, 48(%r9)

    # Next cell
    inc     %rdi
    jmp     .loop_i

.end_loop_i:

    # Restore xmm6-xmm15
    movaps  0(%rsp),   %xmm6
    movaps  16(%rsp),  %xmm7
    movaps  32(%rsp),  %xmm8
    movaps  48(%rsp),  %xmm9
    movaps  64(%rsp),  %xmm10
    movaps  80(%rsp),  %xmm11
    movaps  96(%rsp),  %xmm12
    movaps  112(%rsp), %xmm13
    movaps  128(%rsp), %xmm14
    movaps  144(%rsp), %xmm15

    # Epilogue
    add     $304, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size spark_weno, .-spark_weno
