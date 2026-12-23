    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
# void prefix_sum(long n, const long *a, long *out)
#   rdi = n, rsi = a, rdx = out
prefix_sum:
    vpxor       %xmm0, %xmm0, %xmm0         # ymm0 = running carry (broadcast)
    vpxor       %xmm5, %xmm5, %xmm5         # ymm5 = zero
    cmpq        $4, %rdi
    jl          .Ltail

.Lvec:
    vmovdqu     (%rsi), %ymm1               # [a0,a1,a2,a3]
    vpslldq     $8, %ymm1, %ymm2            # [0,a0,0,a2]
    vpaddq      %ymm2, %ymm1, %ymm1         # [a0,a0+a1,a2,a2+a3]
    vpermq      $0x55, %ymm1, %ymm2         # broadcast element 1
    vpblendd    $0x0F, %ymm5, %ymm2, %ymm2  # [0,0,s1,s1]
    vpaddq      %ymm2, %ymm1, %ymm1         # in-vector prefix sums
    vpaddq      %ymm0, %ymm1, %ymm1         # add carry
    vmovdqu     %ymm1, (%rdx)
    vpermq      $0xFF, %ymm1, %ymm0         # new carry = last element
    addq        $32, %rsi
    addq        $32, %rdx
    subq        $4, %rdi
    cmpq        $4, %rdi
    jge         .Lvec

.Ltail:
    vmovq       %xmm0, %rax                 # scalar running sum
    testq       %rdi, %rdi
    jle         .Ldone
.Lscalar:
    addq        (%rsi), %rax
    movq        %rax, (%rdx)
    addq        $8, %rsi
    addq        $8, %rdx
    decq        %rdi
    jnz         .Lscalar

.Ldone:
    vzeroupper
    ret
    .size   prefix_sum, .-prefix_sum
    .section .note.GNU-stack,"",@progbits
