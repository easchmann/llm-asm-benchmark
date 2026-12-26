# void fft(long n, const double *tw, const double *x, double *y)
# System V AMD64: rdi = n, rsi = tw, rdx = x, rcx = y
# GNU as, AT&T syntax. Uses only SSE2 scalar/packed-move instructions.

        .text
        .globl  fft
        .type   fft, @function
fft:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdx, %r12                  # r12 = x
        mov     %rcx, %r13                  # r13 = y

        # bits = smallest b with (1 << b) >= n
        xor     %r8d, %r8d                  # r8 = bits
        mov     $1, %r9
.Lbits:
        cmp     %rdi, %r9
        jge     .Lbits_done
        shl     $1, %r9
        inc     %r8
        jmp     .Lbits
.Lbits_done:

        # Bit-reversal permutation: y[rev(i)] = x[i] (complex, 16 bytes each)
        xor     %r9d, %r9d                  # r9 = i
.Lbr_i:
        cmp     %rdi, %r9
        jge     .Lbr_end
        mov     %r9, %rax                   # rax = t = i
        xor     %r10d, %r10d                # r10 = rev = 0
        mov     %r8, %rcx                   # rcx = remaining bits
        test    %rcx, %rcx
        jz      .Lbr_rdone
.Lbr_b:
        shl     $1, %r10
        mov     %rax, %r11
        and     $1, %r11
        or      %r11, %r10
        shr     $1, %rax
        dec     %rcx
        jnz     .Lbr_b
.Lbr_rdone:
        mov     %r9, %rax
        shl     $4, %rax                    # byte offset of x[i]
        movdqu  (%r12, %rax), %xmm0
        shl     $4, %r10                    # byte offset of y[rev]
        movdqu  %xmm0, (%r13, %r10)
        inc     %r9
        jmp     .Lbr_i
.Lbr_end:

        # Butterfly stages
        # rbx = step = n/len (starts at n/2 for len = 2)
        mov     %rdi, %rbx
        shr     $1, %rbx
        mov     $2, %r14                    # r14 = len
.Lstage:
        cmp     %rdi, %r14
        jg      .Ldone
        mov     %r14, %r15
        shr     $1, %r15                    # r15 = half
        xor     %ebp, %ebp                  # rbp = s
.Lsblk:
        cmp     %rdi, %rbp
        jge     .Lsdone
        xor     %r8d, %r8d                  # r8 = j
.Lj:
        cmp     %r15, %r8
        jge     .Ljdone

        # w = tw[j*step]
        mov     %r8, %rax
        imul    %rbx, %rax
        shl     $4, %rax
        movsd   (%rsi, %rax), %xmm0        # wr
        movsd   8(%rsi, %rax), %xmm1        # wi

        # r9 = byte offset of a = y[s+j]
        lea     (%rbp, %r8), %r9
        shl     $4, %r9
        # r10 = byte offset of b = y[s+j+half]
        mov     %r15, %r10
        shl     $4, %r10
        add     %r9, %r10

        movsd   (%r13, %r10), %xmm2         # b0
        movsd   8(%r13, %r10), %xmm3        # b1

        # tr = wr*b0 - wi*b1
        movsd   %xmm0, %xmm4
        mulsd   %xmm2, %xmm4                # wr*b0
        movsd   %xmm1, %xmm5
        mulsd   %xmm3, %xmm5                # wi*b1
        subsd   %xmm5, %xmm4                # xmm4 = tr

        # ti = wr*b1 + wi*b0
        mulsd   %xmm3, %xmm0                # wr*b1
        mulsd   %xmm2, %xmm1                # wi*b0
        addsd   %xmm1, %xmm0                # xmm0 = ti

        movsd   (%r13, %r9), %xmm5          # a0
        movsd   8(%r13, %r9), %xmm6         # a1

        # b = a - t
        movsd   %xmm5, %xmm7
        subsd   %xmm4, %xmm7
        movsd   %xmm7, (%r13, %r10)
        movsd   %xmm6, %xmm7
        subsd   %xmm0, %xmm7
        movsd   %xmm7, 8(%r13, %r10)

        # a = a + t
        addsd   %xmm4, %xmm5
        movsd   %xmm5, (%r13, %r9)
        addsd   %xmm0, %xmm6
        movsd   %xmm6, 8(%r13, %r9)

        inc     %r8
        jmp     .Lj
.Ljdone:
        add     %r14, %rbp                  # s += len
        jmp     .Lsblk
.Lsdone:
        shl     $1, %r14                    # len *= 2
        shr     $1, %rbx                    # step /= 2
        jmp     .Lstage

.Ldone:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   fft, .-fft

        .section .note.GNU-stack,"",@progbits
