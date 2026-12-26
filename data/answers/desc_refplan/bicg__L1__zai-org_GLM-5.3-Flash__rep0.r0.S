# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# A is n x m row-major.  s and q are outputs.
# q[i] = sum_j A[i][j] * p[j]
# s[j] = sum_i r[i] * A[i][j]
#
# GNU assembler, AT&T syntax, System V ABI.

    .text
    .globl bicg
    .type  bicg, @function
bicg:
    push %rbx
    push %rbp

    mov  %rdi, %rbp                 # rbp = m
    mov  %rdi, %rbx
    shl  $3, %rbx                   # rbx = 8*m : row stride of A in bytes
    mov  %rbp, %r11
    and  $-4, %r11                  # r11 = m & ~3 : vector (4-element) limit
    mov  24(%rsp), %r10             # r10 = r (7th argument, stack)

    # ---- clear s -------------------------------------------------------
    xor  %eax, %eax                 # j = 0
    vxorps %ymm4, %ymm4, %ymm4
.Lclr_vec:
    cmp  %r11, %rax
    jae  .Lclr_scal
    vmovups %ymm4, (%rcx, %rax, 8)  # s[j..j+3] = 0
    add  $4, %rax
    jmp  .Lclr_vec
.Lclr_scal:
    cmp  %rbp, %rax
    jae  .Lclr_done
    vmovsd %xmm4, (%rcx, %rax, 8)   # s[j] = 0
    inc  %rax
    jmp  .Lclr_scal
.Lclr_done:

    # ---- main loop over rows of A ---------------------------------------
.Lrows:
    vxorps %ymm2, %ymm2, %ymm2      # dot-product accumulator
    vbroadcastss (%r10), %ymm3      # ymm3 = r[i] in every lane

    xor  %eax, %eax                 # j = 0
.Lvloop:
    cmp  %r11, %rax
    jae  .Lvdone
    vmovups (%rdx, %rax, 8), %ymm4  # ymm4 = A[i][j..j+3]
    vmulps (%r9, %rax, 8), %ymm4, %ymm5   # A[i][j..] * p[j..]
    vaddps %ymm5, %ymm2, %ymm2            # accumulate dot product
    vmulps %ymm3, %ymm4, %ymm4            # A[i][j..] * r[i]
    vaddps (%rcx, %rax, 8), %ymm4, %ymm4  # + s[j..]
    vmovups %ymm4, (%rcx, %rax, 8)        # store s[j..]
    add  $4, %rax
    jmp  .Lvloop
.Lvdone:
    # horizontal reduction of ymm2 (partial sums per lane)
    vextractf128 $1, %ymm2, %xmm4
    vaddps %xmm4, %xmm2, %xmm2
    vhaddps %xmm2, %xmm2, %xmm2
    vhaddps %xmm2, %xmm2, %xmm2     # sum in all lanes

    # scalar tail (also handles m < 4 entirely)
    mov  %r11, %rax
.Lsloop:
    cmp  %rbp, %rax
    jae  .Lsdone
    vmovsd (%rdx, %rax, 8), %xmm4   # A[i][j]
    vmulsd (%r9, %rax, 8), %xmm4, %xmm5   # * p[j]
    vaddsd %xmm5, %xmm2, %xmm2            # accumulate
    vmulsd %xmm3, %xmm4, %xmm4            # * r[i]
    vaddsd (%rcx, %rax, 8), %xmm4, %xmm4  # + s[j]
    vmovsd %xmm4, (%rcx, %rax, 8)
    inc  %rax
    jmp  .Lsloop
.Lsdone:
    vmovsd %xmm2, (%r8)             # q[i] = sum

    add  %rbx, %rdx                 # A += 8*m (next row)
    add  $8, %r10                   # r++
    add  $8, %r8                    # q++
    dec  %rsi                       # --n
    jne  .Lrows

    vzeroupper
    pop  %rbp
    pop  %rbx
    ret
    .size bicg, .-bicg
