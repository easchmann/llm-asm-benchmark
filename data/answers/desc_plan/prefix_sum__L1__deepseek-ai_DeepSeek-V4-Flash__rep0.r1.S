    .text
    .globl prefix_sum

# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out

prefix_sum:
    pushq %rbx
    pushq %r12

    xorl  %eax, %eax          # s = 0

    cmpq  $2, %rdi
    jl    .Lscalar_tail

    # vector loop: 2 elements per iteration
    movq  %rdi, %rcx
    andq  $-2, %rcx           # n_main = n & ~1
    leaq  (%rsi,%rcx,8), %r12 # end pointer for reads (a + 8*n_main)
    movq  %rsi, %r8
    movq  %rdx, %r9

.Lvec_loop:
    cmpq  %r12, %r8
    jae   .Lscalar_tail

    movq    (%r8), %xmm0
    movq    8(%r8), %xmm1
    punpcklqdq %xmm1, %xmm0   # xmm0 = [a[i], a[i+1]]

    movdqa %xmm0, %xmm3       # keep original pair

    # prefix within vector
    movdqa %xmm0, %xmm1
    psrldq $8, %xmm1          # [0, a[i]]
    paddq  %xmm1, %xmm0       # [a[i], a[i]+a[i+1]]

    # add previous sum
    movq  %rax, %xmm2
    punpcklqdq %xmm2, %xmm2
    paddq %xmm2, %xmm0

    movdqu %xmm0, (%r9)

    # update sum: add a[i] and a[i+1]
    movq  %xmm3, %rbx         # a[i]
    addq  %rbx, %rax
    psrldq $8, %xmm3
    movq  %xmm3, %rbx         # a[i+1]
    addq  %rbx, %rax

    addq  $16, %r8
    addq  $16, %r9
    jmp   .Lvec_loop

.Lscalar_tail:
    movq  %rdi, %rcx
    andq  $-2, %rcx           # n_main

.Lscalar_loop:
    cmpq  %rdi, %rcx
    jge   .Ldone
    movq  (%rsi,%rcx,8), %rbx
    addq  %rbx, %rax
    movq  %rax, (%rdx,%rcx,8)
    incq  %rcx
    jmp   .Lscalar_loop

.Ldone:
    popq  %r12
    popq  %rbx
    ret
