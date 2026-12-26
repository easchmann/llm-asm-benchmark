# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#
# Row i of B depends only on rows k > i, which are still unmodified
# when row i is processed (i runs upward). So each row is updated as
#     B[i,:] += A[k,i] * B[k,:]   for k = i+1 .. m-1, in increasing k
# and then scaled by alpha. Each element sees the same order of operations
# as the reference loop. mul and add are kept separate (no FMA), so
# rounding matches the reference exactly.

        .text
        .globl  trmm
        .type   trmm, @function
trmm:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        vbroadcastsd %xmm0, %ymm15        # alpha in all lanes
        leaq    0(,%rsi,8), %r8           # r8 = n*8 (B row stride, bytes)
        leaq    0(,%rdi,8), %r9           # r9 = m*8 (A row stride, bytes)
        movq    %rsi, %rbx
        andq    $-4, %rbx                 # rbx = n rounded down to a multiple of 4

        xorq    %r10, %r10                # i = 0
        movq    %rcx, %r11                # r11 = &B[i*n]
        leaq    (%rdx,%r9), %r15          # r15 = &A[(i+1)*m + i]

.Li_loop:
        cmpq    %rdi, %r10
        jge     .Ldone

        leaq    1(%r10), %r12             # k = i+1
        leaq    (%r11,%r8), %r13          # r13 = &B[k*n]
        movq    %r15, %r14                # r14 = &A[k*m + i]

.Lk_loop:
        cmpq    %rdi, %r12
        jge     .Lscale

        vbroadcastsd (%r14), %ymm1        # a = A[k*m + i]
        xorq    %rax, %rax                # j = 0
.Lj_vec:
        cmpq    %rbx, %rax
        jge     .Lj_tail
        vmulpd  (%r13,%rax,8), %ymm1, %ymm2
        vaddpd  (%r11,%rax,8), %ymm2, %ymm2
        vmovupd %ymm2, (%r11,%rax,8)
        addq    $4, %rax
        jmp     .Lj_vec
.Lj_tail:
        cmpq    %rsi, %rax
        jge     .Lk_next
        vmulsd  (%r13,%rax,8), %xmm1, %xmm2
        vaddsd  (%r11,%rax,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%r11,%rax,8)
        incq    %rax
        jmp     .Lj_tail
.Lk_next:
        incq    %r12
        addq    %r8, %r13
        addq    %r9, %r14
        jmp     .Lk_loop

.Lscale:
        xorq    %rax, %rax
.Ls_vec:
        cmpq    %rbx, %rax
        jge     .Ls_tail
        vmulpd  (%r11,%rax,8), %ymm15, %ymm2
        vmovupd %ymm2, (%r11,%rax,8)
        addq    $4, %rax
        jmp     .Ls_vec
.Ls_tail:
        cmpq    %rsi, %rax
        jge     .Li_next
        vmulsd  (%r11,%rax,8), %xmm15, %xmm2
        vmovsd  %xmm2, (%r11,%rax,8)
        incq    %rax
        jmp     .Ls_tail

.Li_next:
        incq    %r10
        addq    %r8, %r11                 # next row of B
        leaq    8(%r15,%r9), %r15         # &A[(i+2)*m + (i+1)]
        jmp     .Li_loop

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   trmm, .-trmm
        .section .note.GNU-stack,"",@progbits
