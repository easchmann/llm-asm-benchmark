# void trmv(long n, const double *L, const double *x, double *y)
# System V AMD64 ABI: rdi = n, rsi = L, rdx = x, rcx = y
#
# y[i] = sum_{j=0..i} L[i*n + j] * x[j]

    .text
    .globl trmv
    .type  trmv, @function

trmv:
    test    %rdi, %rdi
    jle     .Ldone

    mov     %rdi, %r9             # r9  = n
    mov     %rsi, %r10            # r10 = pointer to row i of L
    xor     %r8, %r8              # r8  = i

.Lrow:
    lea     1(%r8), %r11          # r11 = cnt = i + 1 (elements in this row)
    xorpd   %xmm0, %xmm0          # accumulator 0
    xorpd   %xmm1, %xmm1          # accumulator 1
    xor     %eax, %eax            # rax = j
    lea     -3(%r11), %rsi        # limit for 4-wide loop: need j < cnt-3

    # ---- main loop: 4 doubles per iteration ----
.Lvec4:
    cmp     %rsi, %rax
    jge     .Lvec2chk
    movupd  (%r10,%rax,8), %xmm2
    movupd  (%rdx,%rax,8), %xmm3
    mulpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0
    movupd  16(%r10,%rax,8), %xmm4
    movupd  16(%rdx,%rax,8), %xmm5
    mulpd   %xmm5, %xmm4
    addpd   %xmm4, %xmm1
    add     $4, %rax
    jmp     .Lvec4

    # ---- 2-wide loop: need j < cnt-1 ----
.Lvec2chk:
    lea     -1(%r11), %rsi
.Lvec2:
    cmp     %rsi, %rax
    jge     .Ltail
    movupd  (%r10,%rax,8), %xmm2
    movupd  (%rdx,%rax,8), %xmm3
    mulpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0
    add     $2, %rax
    jmp     .Lvec2

    # ---- scalar tail ----
.Ltail:
    cmp     %r11, %rax
    jge     .Lreduce
    movsd   (%r10,%rax,8), %xmm2
    mulsd   (%rdx,%rax,8), %xmm2
    addsd   %xmm2, %xmm0
    inc     %rax
    jmp     .Ltail

    # ---- combine accumulators and store y[i] ----
.Lreduce:
    addpd   %xmm1, %xmm0          # xmm0 = {a0+a2, a1+a3}
    movapd  %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1         # low lane of xmm1 = high lane of xmm0
    addsd   %xmm1, %xmm0          # xmm0[0] = total
    movsd   %xmm0, (%rcx,%r8,8)   # y[i] = total

    # advance row pointer by n doubles
    lea     (%r10,%r9,8), %r10

    inc     %r8
    cmp     %r9, %r8
    jl      .Lrow

.Ldone:
    ret

    .size  trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
