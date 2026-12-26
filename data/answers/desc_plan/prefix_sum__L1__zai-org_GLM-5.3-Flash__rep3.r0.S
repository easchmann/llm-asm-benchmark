    .text
    .globl prefix_sum
    .type  prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
# System V ABI: rdi = n, rsi = a, rdx = out
prefix_sum:
    # rax = running scalar carry s
    xor     %eax, %eax

    mov     %rdi, %rcx              # rcx = n
    mov     %rdi, %r8               # r8  = n
    and     $3, %rcx                # rcx = n mod 4   (scalar prologue count)
    shr     $2, %r8                 # r8  = n >> 2    (vector block count)

    # ---- Loop 1: scalar prologue (front remainder, 0..3 elements) ----
    jrcxz   .Lvec_setup             # rcx == 0 -> skip prologue entirely
.Lscalar_loop:
    add     (%rsi), %rax            # s <- s + a[i]
    mov     %rax, (%rdx)            # out[i] <- s
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     .Lscalar_loop

    # ---- Loop 2: AVX2, blocks of 4 longs (32 bytes) ----
.Lvec_setup:
    test    %r8, %r8
    jz      .Ldone
    vpxor   %xmm1, %xmm1, %xmm1     # ymm1 = zero (blend source for shifted-out lanes)
.Lvec_loop:
    vmovdqu (%rsi), %ymm0           # x = [x0,x1,x2,x3]

    # t1 = [0, x0, x1, x2]
    vpermq  $0x90, %ymm0, %ymm2
    vpblendd $0x3, %ymm1, %ymm2, %ymm2
    vpaddq  %ymm2, %ymm0, %ymm0     # [x0, x0+x1, x1+x2, x2+x3]

    # t2 = [0, 0, x0, x1]
    vpermq  $0x40, %ymm0, %ymm2
    vpblendd $0xf, %ymm1, %ymm2, %ymm2
    vpaddq  %ymm2, %ymm0, %ymm0     # [x0, x0+x1, x0+x1+x2, x1+x2+x3]

    # t3 = [0, 0, 0, x0]
    vpermq  $0x00, %ymm0, %ymm2
    vpblendd $0xff, %ymm1, %ymm2, %ymm2
    vpaddq  %ymm2, %ymm0, %ymm0     # [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3]

    # broadcast old carry and add to every lane
    vmovq   %rax, %xmm3
    vpbroadcastq %xmm3, %ymm4
    vpaddq  %ymm4, %ymm0, %ymm0

    vmovdqu %ymm0, (%rdx)           # store scanned block

    # new carry = lane 3 = c_old + group_total
    vextracti128 $1, %ymm0, %xmm2
    vpextrq $1, %xmm2, %rax

    add     $32, %rsi
    add     $32, %rdx
    dec     %r8
    jnz     .Lvec_loop

.Ldone:
    vzeroupper
    ret

    .size prefix_sum, .-prefix_sum
