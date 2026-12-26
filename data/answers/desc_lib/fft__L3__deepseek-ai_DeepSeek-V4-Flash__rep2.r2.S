.text
.globl fft
fft:
    # rdi = n
    # rsi = tw (twiddle factors)
    # rdx = x input
    # rcx = y output
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # n == 1? Just copy x into y, done.
    cmp $1, %rdi
    jne .L_fft_normal
    movsd (%rdx), %xmm0
    movsd 8(%rdx), %xmm1
    movsd %xmm0, (%rcx)
    movsd %xmm1, 8(%rcx)
    jmp .L_fft_end

.L_fft_normal:
    # ---- Step 1: Bit-reversal permutation of input into y ----
    xor %r8, %r8          # j = 0
    lea (%rdx), %r9       # ptr to x base
    lea (%rcx), %r10      # ptr to y base

    # Compute log2(n) into r15
    mov %rdi, %rax
    xor %r15d, %r15d
.L_log2:
    inc %r15d
    shr %rax
    jnz .L_log2
    dec %r15d              # log2(n)-1 in r15d

.L_br_loop:
    # Compute bit-reversed(r8) into r11
    mov %r8, %rax          # value to reverse
    xor %r11, %r11         # reversed = 0
    mov %r15d, %r14d       # bit position = log2(n)-1
    
.L_br_bit:
    test %r14d, %r14d
    js .L_br_done
    # extract bit from position r14d of rax
    mov %rax, %rbx
    mov %r14d, %ecx
    shr %cl, %rbx
    and $1, %rbx
    # place at position (log2(n)-1 - r14d) of reversed
    mov %r15d, %edx
    sub %r14d, %edx
    mov %edx, %ecx
    shl %cl, %rbx
    or %rbx, %r11
    dec %r14d
    jmp .L_br_bit
.L_br_done:
    # r11 = bit-reversed(j)
    lea (%r9, %r11, 8), %r13   # ptr to x[reversed] (complex = 2 doubles, so *8)
    lea (%r10, %r8, 8), %r14   # ptr to y[j]
    movsd (%r13), %xmm0
    movsd 8(%r13), %xmm1
    movsd %xmm0, (%r14)
    movsd %xmm1, 8(%r14)
    inc %r8
    cmp %rdi, %r8
    jl .L_br_loop

    # ---- Step 2: Iterative FFT butterflies ----
    mov $1, %r12               # length of sub-transform = 1 initially
.L_outer:
    cmp %rdi, %r12
    jge .L_fft_done
    mov %r12, %r13             # step = length
    shl $1, %r13               # step = 2*length

    # twiddle index pointer = tw base
    lea (%rsi), %r14           # twiddle base

    # loop over blocks
    xor %r15, %r15             # block start = 0
.L_block:
    # process one block from r15 to r15+length
    xor %rbx, %rbx             # k = 0
.L_butter:
    # compute indices: i0 = r15 + k, i1 = i0 + length
    mov %r15, %rax
    add %rbx, %rax             # i0
    lea (%r10, %rax, 8), %r9   # ptr y[i0]
    mov %rax, %r11
    add %r12, %r11             # i1
    lea (%r10, %r11, 8), %r8   # ptr y[i1]

    # load w = tw[k]
    # each complex entry is 2 doubles = 16 bytes, so offset = rbx*16
    # scale factor cannot be 16, so compute it manually: rbx << 4
    mov %rbx, %rax
    shl $4, %rax               # rax = rbx * 16
    movsd (%r14, %rax), %xmm2   # real part of w
    movsd 8(%r14, %rax), %xmm3  # imag part of w

    # load y0, y1
    movsd (%r9), %xmm4
    movsd 8(%r9), %xmm5
    movsd (%r8), %xmm6
    movsd 8(%r8), %xmm7

    # compute temp = y1 * w
    # (a+bi)*(c+di) = (ac-bd) + (ad+bc)i
    # where a=y1.re, b=y1.im, c=w.re, d=w.im
    movsd %xmm6, %xmm0
    mulsd %xmm2, %xmm0    # a*c
    movsd %xmm7, %xmm1
    mulsd %xmm3, %xmm1    # b*d
    subsd %xmm1, %xmm0    # ac - bd  -> temp.re
    movsd %xmm0, %xmm8    # save re

    movsd %xmm6, %xmm0
    mulsd %xmm3, %xmm0    # a*d
    movsd %xmm7, %xmm1
    mulsd %xmm2, %xmm1    # b*c
    addsd %xmm1, %xmm0    # ad + bc -> temp.im
    movsd %xmm0, %xmm9    # save im

    # y0 + temp -> store at y0
    movsd %xmm4, %xmm0
    addsd %xmm8, %xmm0
    movsd %xmm0, (%r9)
    movsd %xmm5, %xmm0
    addsd %xmm9, %xmm0
    movsd %xmm0, 8(%r9)

    # y0 - temp -> store at y1
    movsd %xmm4, %xmm0
    subsd %xmm8, %xmm0
    movsd %xmm0, (%r8)
    movsd %xmm5, %xmm0
    subsd %xmm9, %xmm0
    movsd %xmm0, 8(%r8)

    inc %rbx
    cmp %r12, %rbx
    jl .L_butter

    # next block
    add %r13, %r15
    cmp %rdi, %r15
    jl .L_block

    # double length
    mov %r13, %r12
    jmp .L_outer

.L_fft_done:
.L_fft_end:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
