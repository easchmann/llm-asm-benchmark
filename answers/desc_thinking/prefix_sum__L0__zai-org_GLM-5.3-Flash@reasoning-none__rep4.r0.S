# ---------------------------------------------------------------------------
# void prefix_sum(long n, const long *a, long *out)
#
# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention.
#     %rdi = n, %rsi = a, %rdx = out
#
# Computes  out[i] = a[0] + a[1] + ... + a[i]  for i = 0 .. n-1.
#
# Blocks of four int64 values are handled by an AVX2 loop using an in-block
# parallel prefix scan over the four 64-bit lanes; the grand total of all
# previous blocks is carried along as a broadcast vector and added to each
# block.  The remaining (n & 3) values are done in a small scalar loop.
# ---------------------------------------------------------------------------

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
    .p2align 4
prefix_sum:
    # %rdi = n, %rsi = a, %rdx = out
    movq    %rdi, %r9               # r9 = n
    movq    %rdi, %rax
    andq    $-4, %rax               # rax = n & ~3   (elements covered by vector loop)
    leaq    (%rsi,%rax,8), %r8      # r8 = a + 8*rax = end of vectorized part

    vpxor   %ymm2, %ymm2, %ymm2     # ymm2 = zero (blend source)
    vpxor   %ymm4, %ymm4, %ymm4     # ymm4 = broadcast running total (starts at 0)

.Lvec_loop:
    cmpq    %r8, %rsi               # full 4-value block left?
    jae     .Ltail

    vmovdqu (%rsi), %ymm0           # v = [v0 v1 v2 v3]

    # ---- step 1:  t[i] = v[i] + v[i-1] -------------------------------------
    vpermq  $0x90, %ymm0, %ymm1     #        [v0 v0 v1 v2]
    vpblendd $0x03, %ymm2, %ymm1, %ymm1
                                    #        [ 0 v0 v1 v2]
    vpaddq  %ymm1, %ymm0, %ymm0     # t = [ v0  v0+v1  v1+v2  v2+v3 ]

    # ---- step 2:  p[i] = t[i] + t[i-2] -------------------------------------
    vpermq  $0x40, %ymm0, %ymm1     #        [t0 t0 t0 t1]
    vpaddq  %ymm1, %ymm0, %ymm3     # u = [ 2*t0  t1+t0  t2+t0  t3+t1 ]
    vpblendd $0x0F, %ymm0, %ymm3, %ymm3
                                    # p = [ t0  t1  t2+t0  t3+t1 ]
                                    #   = [ v0  v0+v1  v0+v1+v2  v0+v1+v2+v3 ]

    # ---- add carry of previous blocks, store, refresh carry ----------------
    vpaddq  %ymm4, %ymm3, %ymm3     # s = p + broadcast running total
    vmovdqu %ymm3, (%rdx)
    vpermq  $0xFF, %ymm3, %ymm4     # ymm4 = s[3] broadcast = new running total

    addq    $32, %rsi
    addq    $32, %rdx
    jmp     .Lvec_loop

.Ltail:                             # handle remaining n & 3 values scalar
    subq    %rax, %r9               # r9 = n - (n & ~3)   (0..3)
    vmovq   %xmm4, %rax             # rax = scalar running sum (0 when vector loop never ran)
    testq   %r9, %r9
    jz      .Ldone
.Ltail_loop:
    addq    (%rsi), %rax            # rax += a[i]
    movq    %rax, (%rdx)            # out[i] = rax
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r9
    jnz     .Ltail_loop
.Ldone:
    vzeroupper
    ret

    .size   prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
