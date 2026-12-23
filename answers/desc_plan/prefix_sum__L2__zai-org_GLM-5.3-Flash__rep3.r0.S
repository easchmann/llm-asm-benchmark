# prefix_sum(long n, const long *a, long *out)
# out[i] = a[0] + a[1] + ... + a[i]
#
# System V AMD64: n = RDI, a = RSI, out = RDX.  Leaf, no stack frame,
# no callee-saved registers touched.  Uses AVX2 (no AVX-512).

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
    .align  16
prefix_sum:
    mov     %rdi, %rcx                  # RCX = number of 4-element blocks
    shr     $2, %rcx
    vpxor   %ymm4, %ymm4, %ymm4         # carry vector C = {0,0,0,0}
    vpxor   %ymm15, %ymm15, %ymm15      # permanent zero vector (blend source)
    test    %rcx, %rcx
    je      .Lno_blocks

.Lvloop:
    # ---- load block v = [v0,v1,v2,v3] ----
    vmovdqu (%rsi), %ymm0

    # ---- step 1: s = v + [0, v0, v1, v2] = [v0, v0+v1, v1+v2, v2+v3] ----
    vpermq  $0x90, %ymm0, %ymm1         # ymm1 = [v0, v0, v1, v2]
    vpblendd $0x03, %ymm15, %ymm1, %ymm1  # ymm1 = [0, v0, v1, v2]
    vpaddq  %ymm1, %ymm0, %ymm0         # s    = [v0, v0+v1, v1+v2, v2+v3]

    # ---- step 2: g2 = s2 + s0, g3 = s3 + s1; lanes 0,1 taken from copy ----
    vmovdqa %ymm0, %ymm2                # scopy = s
    vpermq  $0x40, %ymm0, %ymm1         # ymm1 = [s0, s0, s0, s1]
    vpaddq  %ymm1, %ymm0, %ymm0         # f'   = [2s0, 2s1, s2+s0, s3+s1]
                                        #      lanes 2,3 already the true prefix
    vpblendd $0x0F, %ymm2, %ymm0, %ymm0 # f    = [s0, s1, s2+s0, s3+s1]
                                        #      = [v0, v0+v1, v0+v1+v2, v0+v1+v2+v3]

    # ---- add carry from previous blocks, store, update carry ----
    vpaddq  %ymm4, %ymm0, %ymm0         # g    = f + C  (true inclusive prefix sums)
    vpermq  $0xFF, %ymm0, %ymm4         # C    = broadcast(g3) = total so far
    vmovdqu %ymm0, (%rdx)

    add     $32, %rsi
    add     $32, %rdx
    dec     %rcx
    jnz     .Lvloop

    # carry C is broadcast: complete sum of all vector-processed elements
    vpextrq $1, %xmm4, %rax             # RAX = running scalar sum
    jmp     .Ltail

.Lno_blocks:
    xor     %eax, %eax                  # n < 4 : scalar sum starts at 0

.Ltail:
    and     $3, %rdi                    # RDI = n & 3 remaining elements
    test    %rdi, %rdi
    je      .Ldone
.Lsloop:
    mov     (%rsi), %r8
    add     %r8, %rax
    mov     %rax, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .Lsloop

.Ldone:
    vzeroupper
    ret
    .size   prefix_sum, . - prefix_sum
