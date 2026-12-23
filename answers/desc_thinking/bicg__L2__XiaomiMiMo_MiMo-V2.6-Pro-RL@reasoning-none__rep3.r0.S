        .text
        .globl bicg
        .type bicg, @function
bicg:
        mov     %rdi, %r10          # m
        mov     %rsi, %r11          # n
        mov     %rcx, %r8           # s
        mov     %r8, %rsi           # s
        mov     %r9, %r12           # q

        # Zero-initialize s (length m)
        xor     %rax, %rax
        mov     %rdi, %rdx          # m
.zero_s:
        movsd   %xmm0, (%rsi,%rax,8)
        inc     %rax
        cmp     %rax, %rdx
        jg     .zero_s

        # Zero-initialize q (length n)
        xor     %rax, %rax
.zero_q:
        movsd   %xmm0, (%r12,%rax,8)
        inc     %rax
        cmp     %rax, %r11
        jg     .zero_q

        mov     8(%rsp), %r13       # p
        mov     16(%rsp), %r14      # r

        xor     %rax, %rax          # i = 0
.row:
        # Load r[i]
        movsd   (%r14,%rax,8), %xmm1
        movddup %xmm1, %xmm1        # replicate r[i] in both lanes

        mov     %rdx, %rcx          # m
        xor     %rdx, %rdx          # j = 0
        shr     $1, %rcx            # number of 2-element blocks
        jz      .odd_tail

.col_loop:
        movupd  (%rdi,%rdx,8), %xmm2    # A[i][j..j+1]
        movupd  (%r13,%rdx,8), %xmm3    # p[j..j+1]
        mulpd   %xmm2, %xmm3
        addpd   %xmm3, (%r12,%rax,8)    # q[i] += ...

        mulpd   %xmm2, %xmm1
        addpd   %xmm1, (%rsi,%rdx,8)    # s[j..j+1] += ...

        movddup %xmm1, %xmm1            # restore replicated r[i]

        add     $2, %rdx
        mov     8(%rsp), %r13
        dec     %rcx
        jnz     .col_loop

        # restore r[i] value for final loop if needed
        movsd   (%r14,%rax,8), %xmm1

.odd_tail:
        mov     %r10, %rcx          # m
        and     $1, %rcx
        jz      .row_done

        movsd   (%rdi,%rdx,8), %xmm2    # A[i][m-1]
        movsd   (%r13,%rdx,8), %xmm3    # p[m-1]
        mulsd   %xmm2, %xmm3
        addsd   %xmm3, (%r12,%rax,8)

        movsd   (%r14,%rax,8), %xmm4
        mulsd   %xmm2, %xmm4
        addsd   %xmm4, (%rsi,%rdx,8)

.row_done:
        inc     %rax
        cmp     %rax, %r11
        jg      .row

        ret
        .size bicg, .-bicg
