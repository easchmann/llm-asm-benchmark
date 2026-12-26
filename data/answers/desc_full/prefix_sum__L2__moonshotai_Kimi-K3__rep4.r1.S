    .text
    .globl  prefix_sum
    .type   prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
#   rdi = n, rsi = a, rdx = out
# Computes out[i] = a[0] + ... + a[i].
#
# Processes 4 elements per iteration with AVX2:
#   within-block prefix sums, plus a broadcast running total.
# Remaining n % 4 elements handled with a scalar loop.

prefix_sum:
    xor     %eax, %eax              # running sum s = 0
    mov     %rdi, %rcx
    shr     $2, %rcx                # number of full 4-element blocks
    je      .Ltail_count

    vpxor   %xmm4, %xmm4, %xmm4     # ymm4 = running sum, broadcast to all lanes

.Lblock:
    vmovdqu (%rsi), %ymm0           # ymm0 = [a0 a1 a2 a3]
    vpslldq $8, %ymm0, %ymm1        # ymm1 = [ 0 a0  0 a2]   (per 128-bit lane)
    vpaddq  %ymm1, %ymm0, %ymm0     # ymm0 = [a0  a0+a1  a2  a2+a3]
    vperm2i128 $0x08, %ymm0, %ymm0, %ymm1   # ymm1 = [0 0 a0 a0+a1]
    vpshufd $0xEE, %ymm1, %ymm1     # ymm1 = [0 0 a0+a1 a0+a1]
    vpaddq  %ymm1, %ymm0, %ymm0     # ymm0 = [p0 p1 p2 p3] (in-block prefix)
    vpaddq  %ymm4, %ymm0, %ymm2     # add running sum from previous blocks
    vmovdqu %ymm2, (%rdx)
    vpermq  $0xff, %ymm2, %ymm4     # new running sum = lane 3, broadcast
    add     $32, %rsi
    add     $32, %rdx
    dec     %rcx
    jne     .Lblock

    vpextrq $1, %xmm4, %rax         # scalar running sum for the tail

.Ltail_count:
    mov     %rdi, %rcx
    and     $3, %rcx                # remaining n % 4 elements
    je      .Ldone
.Ltail:
    add     (%rsi), %rax
    mov     %rax, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jne     .Ltail

.Ldone:
    vzeroupper
    ret

    .size   prefix_sum, .-prefix_sum
    .section .note.GNU-stack,"",@progbits
