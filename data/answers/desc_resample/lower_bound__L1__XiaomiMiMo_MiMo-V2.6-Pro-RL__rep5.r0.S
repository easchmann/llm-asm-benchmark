# void lower_bound(long n, const long *sorted, long q,
#                  const long *keys, long *idx);
#
# System V AMD64 ABI:  rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx
#
# For every query the answer lies in [base, hi] (inclusive) with
# base=0, hi=n initially, and each step does
#     mid = (base+hi)/2
#     if sorted[mid] < key : base = mid+1   else : hi = mid
# base == hi at the end is the wanted lower bound (== n is possible).
#
# Queries are handled in batches of four so that the four independent
# searches can overlap their memory accesses (MLP).

        .text
        .p2align 4
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $24, %rsp

        # [rsp+0]  = n
        # [rsp+8]  = number of search steps (rounds)
        # [rsp+16] = remaining 4-query batches

        movq    %rdi, (%rsp)         # n
        movq    %rsi, %r14           # r14 = sorted   (constant)
        movq    %rcx, %r13           # r13 = keys  (cursor)
        movq    %r8,  %r12           # r12 = idx   (cursor)

        bsrq    %rdi, %rax           # floor(log2(n)),  n >= 1
        incq    %rax                 # >= ceil(log2(n+1)) steps are enough
        movq    %rax, 8(%rsp)

        movq    %rdx, %rax
        shrq    $2, %rax             # batches of four queries
        movq    %rax, 16(%rsp)
        andq    $3, %rdx             # 0..3 leftover queries
        jz      .Lgroups

# ---------------------------------------------------------------------------
# 1..3 leftover queries: plain loop, one query at a time
# ---------------------------------------------------------------------------
.Ltail:
        xorq    %r8, %r8             # base = 0
        movq    (%rsp), %r9          # hi   = n
.Ltail_loop:
        cmpq    %r8, %r9
        je      .Ltail_store
        leaq    (%r8,%r9), %rax
        shrq    $1, %rax             # mid = (base+hi)/2
        movq    (%r14,%rax,8), %rcx  # sorted[mid]
        cmpq    (%r13), %rcx         # flags = sorted[mid] - key
        leaq    1(%rax), %rdi        # mid+1
        cmovl   %rdi, %r8            # v <  key -> base = mid+1
        cmovge  %rax, %r9            # v >= key -> hi   = mid
        jmp     .Ltail_loop
.Ltail_store:
        movq    %r8, (%r12)
        addq    $8, %r13
        addq    $8, %r12
        decq    %rdx
        jnz     .Ltail

# ---------------------------------------------------------------------------
# batches of four queries: four interleaved binary searches
# ---------------------------------------------------------------------------
.Lgroups:
        movq    16(%rsp), %rdx
        testq   %rdx, %rdx
        jz      .Ldone

.Lgroup:
        movq    (%rsp), %rax         # n
        xorq    %r8,  %r8
        movq    %rax, %r9            # q0: base/hi
        xorq    %r10, %r10
        movq    %rax, %r11           # q1
        xorq    %rbx, %rbx
        movq    %rax, %rbp           # q2
        xorq    %rsi, %rsi
        movq    %rax, %r15           # q3
        movq    8(%rsp), %rdx        # remaining rounds

        .p2align 4
.Lround:
        # ---- query 0 : [r8,r9], key = keys[0] ----
        cmpq    %r8, %r9
        je      .Lane0_done
        leaq    (%r8,%r9), %rax
        shrq    $1, %rax
        movq    (%r14,%rax,8), %rcx
        cmpq    (%r13), %rcx
        leaq    1(%rax), %rdi
        cmovl   %rdi, %r8
        cmovge  %rax, %r9
.Lane0_done:
        # ---- query 1 : [r10,r11], key = keys[1] ----
        cmpq    %r10, %r11
        je      .Lane1_done
        leaq    (%r10,%r11), %rax
        shrq    $1, %rax
        movq    (%r14,%rax,8), %rcx
        cmpq    8(%r13), %rcx
        leaq    1(%rax), %rdi
        cmovl   %rdi, %r10
        cmovge  %rax, %r11
.Lane1_done:
        # ---- query 2 : [rbx,rbp], key = keys[2] ----
        cmpq    %rbx, %rbp
        je      .Lane2_done
        leaq    (%rbx,%rbp), %rax
        shrq    $1, %rax
        movq    (%r14,%rax,8), %rcx
        cmpq    16(%r13), %rcx
        leaq    1(%rax), %rdi
        cmovl   %rdi, %rbx
        cmovge  %rax, %rbp
.Lane2_done:
        # ---- query 3 : [rsi,r15], key = keys[3] ----
        cmpq    %rsi, %r15
        je      .Lane3_done
        leaq    (%rsi,%r15), %rax
        shrq    $1, %rax
        movq    (%r14,%rax,8), %rcx
        cmpq    24(%r13), %rcx
        leaq    1(%rax), %rdi
        cmovl   %rdi, %rsi
        cmovge  %rax, %r15
.Lane3_done:
        decq    %rdx
        jnz     .Lround

        # all four searches have converged
        movq    %r8,  (%r12)
        movq    %r10, 8(%r12)
        movq    %rbx, 16(%r12)
        movq    %rsi, 24(%r12)
        addq    $32, %r13
        addq    $32, %r12
        decq    16(%rsp)
        jnz     .Lgroup

.Ldone:
        addq    $24, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
