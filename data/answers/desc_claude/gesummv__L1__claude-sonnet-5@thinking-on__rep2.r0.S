        .text
        .globl  gesummv
        .type   gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B, double *tmp,
#              const double *x, double *y)
#
# Integer args:  rdi=n, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y
# FP args:       xmm0=alpha, xmm1=beta

gesummv:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r15          # r15 = n
        test    %r15, %r15
        jle     .Lend

        mov     %rsi, %r12          # r12 = A
        mov     %rdx, %r13          # r13 = B
        mov     %rcx, %rbx          # rbx = tmp
        mov     %r8,  %r14          # r14 = x
        # y stays in %r9
        # alpha stays in %xmm0, beta stays in %xmm1

        xor     %r10, %r10         # i = 0

.Louter:
        xorpd   %xmm2, %xmm2       # suma = 0
        xorpd   %xmm3, %xmm3       # sumb = 0
        xor     %r11, %r11         # j = 0

        mov     %r10, %rax
        imul    %r15, %rax         # rax = i*n
        lea     (%r12,%rax,8), %rcx   # rowA = A + i*n*8
        lea     (%r13,%rax,8), %rdx   # rowB = B + i*n*8

.Linner:
        cmp     %r11, %r15
        jle     .Linner_done

        movsd   (%rcx,%r11,8), %xmm4   # A[i][j]
        movsd   (%r14,%r11,8), %xmm5   # x[j]
        mulsd   %xmm5, %xmm4
        addsd   %xmm4, %xmm2

        movsd   (%rdx,%r11,8), %xmm6   # B[i][j]
        mulsd   %xmm5, %xmm6
        addsd   %xmm6, %xmm3

        inc     %r11
        jmp     .Linner

.Linner_done:
        movsd   %xmm2, (%rbx,%r10,8)   # tmp[i] = suma

        movsd   %xmm0, %xmm4
        mulsd   %xmm2, %xmm4            # alpha*suma
        movsd   %xmm1, %xmm5
        mulsd   %xmm3, %xmm5            # beta*sumb
        addsd   %xmm5, %xmm4
        movsd   %xmm4, (%r9,%r10,8)     # y[i]

        inc     %r10
        cmp     %r10, %r15
        jg      .Louter

.Lend:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret

        .size   gesummv, .-gesummv
