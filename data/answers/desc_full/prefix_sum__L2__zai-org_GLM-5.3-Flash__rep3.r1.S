# prefix_sum(long n, const long *a, long *out)
# Computes the inclusive prefix sum of `a` into `out`.
#
# System V AMD64 ABI, GNU assembler, AT&T syntax.
# AVX2 version: processes 4 int64 lanes per iteration with an in-register
# Hillis-Steele scan (two steps), adds the running carry to the finished
# block, then finishes any remainder (n & 3) elements scalars.
#
# Register usage (System V):
#   rdi = n   rsi = a   rdx = out
#   rcx = full 4-lane block count
#   r9  = tail element count (n & 3)
#   rsi/rdx advanced by 32 bytes per vector block, 8 bytes per scalar
#   r11 = scalar running carry for the tail
#   ymm3 = broadcast vector carry across vector blocks
#
# Note on AT&T vpblendd operand order:
#   vpblendd $imm, %ymmA, %ymmB, %dst
# Intel form: VPBLENDD dst, ymmB, ymmA, imm.  A set imm bit selects ymmA
# (the FIRST source after the immediate); a clear bit selects ymmB.

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    # rcx = n / 4  (number of full 4-element blocks)
    mov     %rdi, %rcx
    shr     $2, %rcx
    # r9 = n % 4  (tail elements, 0..3; n >= 1)
    mov     %rdi, %r9
    and     $3, %r9

    # vector carry = 0
    vpxor   %ymm3, %ymm3, %ymm3

    test    %rcx, %rcx
    jz      .Ltail_start

    /*
     * Vector main loop: 4 int64s per iteration.
     * Starting from v = [a0, a1, a2, a3] and carry c:
     *   s1 = scan1(v) = [a0, a0+a1, a1+a2, a2+a3]
     *   s2 = scan2(s1): lanes 2,3 = s1 + perm2(s1)
     *        lane2 = a0+a1+a2, lane3 = a0+a1+a2+a3
     *   block = [s1_0, s1_1, s2_2, s2_3]
     *   out block = block + c (broadcast to all lanes)
     *   new carry = lane3 of the result
     */
.Lvec_loop:
    vmovdqu (%rsi), %ymm0                    # ymm0 = [a0, a1, a2, a3]

    # ---- scan step 1 (distance 1) ----
    vpermq  $0x90, %ymm0, %ymm1              # ymm1 = [a0, a0, a1, a2]
    vpaddq  %ymm1, %ymm0, %ymm1              # ymm1 = [2a0, a0+a1, a1+a2, a2+a3]
    vpblendd $0x0e, %ymm1, %ymm0, %ymm1      # bits 1-3 set -> ymm1; bit 0 clear -> ymm0
                                             # ymm1 = s1 = [a0, a0+a1, a1+a2, a2+a3]

    # ---- scan step 2 (distance 2) ----
    vpermq  $0x40, %ymm1, %ymm2              # ymm2 = [s1_0, s1_0, s1_0, s1_1]
    vpaddq  %ymm1, %ymm2, %ymm2              # ymm2 = [2a0, 2a0+a1, a0+a1+a2, a0+a1+a2+a3]

    # ---- final block: lanes 0,1 from s1, lanes 2,3 from step-2 result ----
    vpblendd $0x03, %ymm1, %ymm2, %ymm2      # bits 0,1 set -> ymm1 (s1); bits 2,3 clear -> ymm2
                                             # ymm2 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    # ---- fold carry into every lane, store ----
    vpaddq  %ymm3, %ymm2, %ymm2              # out = block + c

    vmovdqu %ymm2, (%rdx)

    # new carry = last element, broadcast for next block
    vpermq  $0xff, %ymm2, %ymm3

    add     $32, %rsi
    add     $32, %rdx
    dec     %rcx
    jnz     .Lvec_loop

.Ltail_start:
    # Scalar carry = low 64 bits of vector carry (yp broadcast, so lane 0 == lane 3).
    vmovq   %xmm3, %r11

    # Scalar tail: r9 elements, r9 may be 0.
    test    %r9, %r9
    jz      .Ldone

.Ltail_loop:
    mov     (%rsi), %rax
    add     %rax, %r11
    mov     %r11, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
    dec     %r9
    jnz     .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size   prefix_sum, .-prefix_sum
