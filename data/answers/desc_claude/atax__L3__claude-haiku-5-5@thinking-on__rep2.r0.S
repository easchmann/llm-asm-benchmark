# atax.S
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# Computes tmp = A*x (length m), then y = A^T * tmp (length n).
# Uses SSE2 packed double arithmetic with unaligned loads/stores.
# Calls no other functions.
#
# Arguments (System V): rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp

        .text
        .globl  atax
        .type   atax, @function

atax:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rsi, %r11              # r11 = n
        movq    %rdx, %rbx              # rbx = A base
        movq    %r11, %r15
        andq    $-2, %r15               # r15 = n rounded down to even (vector limit)

        # ---- Step 1: tmp[i] = sum_j A[i*n + j] * x[j] ----
        xorl    %r13d, %r13d            # i = 0
        movq    %rbx, %r12              # r12 = pointer to row i
.Lrow1:
        cmpq    %rdi, %r13
        jge     .Lrow1_end
        xorpd   %xmm0, %xmm0            # packed accumulator
        xorl    %eax, %eax              # j = 0
.Lvec1:
        cmpq    %r15, %rax
        jge     .Lvec1_end
        movupd  (%r12,%rax,8), %xmm1
        movupd  (%rcx,%rax,8), %xmm2
        mulpd   %xmm2, %xmm1
        addpd   %xmm1, %xmm0
        addq    $2, %rax
        jmp     .Lvec1
.Lvec1_end:
        movapd  %xmm0, %xmm1
        unpckhpd %xmm1, %xmm1           # xmm1 = [hi, hi]
        addsd   %xmm1, %xmm0            # xmm0.lo = lo + hi
.Ltail1:
        cmpq    %r11, %rax
        jge     .Lstore1
        movsd   (%r12,%rax,8), %xmm1
        mulsd   (%rcx,%rax,8), %xmm1
        addsd   %xmm1, %xmm0
        incq    %rax
        jmp     .Ltail1
.Lstore1:
        movsd   %xmm0, (%r9,%r13,8)     # tmp[i] = result
        leaq    (%r12,%r11,8), %r12     # next row
        incq    %r13
        jmp     .Lrow1
.Lrow1_end:

        # ---- Step 2: y[0..n-1] = 0 ----
        xorpd   %xmm0, %xmm0
        xorl    %eax, %eax
.Lz_vec:
        cmpq    %r15, %rax
        jge     .Lz_tail
        movupd  %xmm0, (%r8,%rax,8)
        addq    $2, %rax
        jmp     .Lz_vec
.Lz_tail:
        cmpq    %r11, %rax
        jge     .Lz_done
        movsd   %xmm0, (%r8,%rax,8)
        incq    %rax
        jmp     .Lz_tail
.Lz_done:

        # ---- Step 3: y[j] += A[i*n + j] * tmp[i] for each row i ----
        xorl    %r13d, %r13d            # i = 0
        movq    %rbx, %r12              # r12 = pointer to row i
.Lrow2:
        cmpq    %rdi, %r13
        jge     .Lrow2_end
        movsd   (%r9,%r13,8), %xmm3
        unpcklpd %xmm3, %xmm3           # broadcast tmp[i] to both lanes
        xorl    %eax, %eax              # j = 0
.Lvec2:
        cmpq    %r15, %rax
        jge     .Lvec2_end
        movupd  (%r12,%rax,8), %xmm1
        mulpd   %xmm3, %xmm1
        movupd  (%r8,%rax,8), %xmm2
        addpd   %xmm1, %xmm2
        movupd  %xmm2, (%r8,%rax,8)
        addq    $2, %rax
        jmp     .Lvec2
.Lvec2_end:
.Ltail2:
        cmpq    %r11, %rax
        jge     .Lnext2
        movsd   (%r12,%rax,8), %xmm1
        mulsd   %xmm3, %xmm1
        addsd   (%r8,%rax,8), %xmm1
        movsd   %xmm1, (%r8,%rax,8)
        incq    %rax
        jmp     .Ltail2
.Lnext2:
        leaq    (%r12,%r11,8), %r12
        incq    %r13
        jmp     .Lrow2
.Lrow2_end:

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
