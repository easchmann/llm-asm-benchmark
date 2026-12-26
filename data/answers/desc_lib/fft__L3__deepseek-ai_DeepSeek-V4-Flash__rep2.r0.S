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
    # Use a store-limited approach (in-place style) with y as temp.
    xor %r8, %r8          # j = 0
    lea (%rdx), %r9       # ptr to x
    lea (%rcx), %r10      # ptr to y

.L_br_loop:
    # j in r8, bit-reversed index in r11
    # First compute bit-reversed(j)
    mov %r8, %rax
    mov %rdi, %rbx
    dec %rbx              # n-1 for masking
    # simple loop: reverse bits using 64-bit but only low log2(n) bits matter
    xor %ecx, %ecx        # reversed = 0
    mov %rdi, %r12        # n for shift count
    # use looplog(n) times
    mov %rdi, %r13
    shr $1, %r13          # n/2  (log2 shift counter base)
    # shift counter = log2(n)-1 we use r14 as bit position
    mov %rdi, %r14
    # compute log2(n)
    xor %r15d, %r15d
    mov %rdi, %rax
.L_log2:
    inc %r15d
    shr %rax
    jnz .L_log2
    dec %r15d              # log2(n)-1 in r15d

    # bit reversal:
    mov %r8, %rax
    xor %ecx, %ecx
    mov %r15d, %r14d       # shift count for extraction
    
.L_br_bit:
    test %r14d, %r14d
    js .L_br_done
    # extract bit at position r14d
    mov %r8, %rbx
    shr %cl, %rbx          # shift r11 by cl? use mov cl
    # better: use shift count in r14d
    mov %r8, %rbx
    mov %r14d, %ecx
    shr %cl, %rbx
    and $1, %rbx
    # put into reversed at position (log2(n)-1 - r14d)
    mov %r15d, %edx
    sub %r14d, %edx        # edx = log2(n)-1 - r14d
    shl %cl, %rbx          # shift by edx count (use cl again)
    # but needs correct count; use rcx
    mov %edx, %ecx
    shl %cl, %rbx
    or %rbx, %rcx
    dec %r14d
    jmp .L_br_bit
.L_br_done:
    # rcx has bit-reversed j
    lea (%rdx, %rcx, 8), %r13   # pointer to x[reversed]
    lea (%r10, %r8, 8), %r14    # pointer to y[j]  (j*8 because complex=2 doubles)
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

    # twiddle index pointer = tw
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

    # load w = tw[k] from r14+rbx*8 (tw pointer base)
    movsd (%r14, %rbx, 8), %xmm2   # real part
    movsd 8(%r14, %rbx, 8), %xmm3   # imag part

    # load y0, y1
    movsd (%r9), %xmm4
    movsd 8(%r9), %xmm5
    movsd (%r8), %xmm6
    movsd 8(%r8), %xmm7

    # compute temp = y1 * w
    # (a+bi)*(c+di) = (ac-bd) + (ad+bc)i
    movsd %xmm6, %xmm0
    mulsd %xmm2, %xmm0    # ac
    movsd %xmm7, %xmm1
    mulsd %xmm3, %xmm1    # bd (imag*imag) but a,c real; b,d imag
    subsd %xmm1, %xmm0    # ac - bd  -> re temp
    movaps %xmm0, %xmm8   # save re

    movsd %xmm6, %xmm0
    mulsd %xmm3, %xmm0    # a*d
    movsd %xmm7, %xmm1
    mulsd %xmm2, %xmm1    # b*c
    addsd %xmm1, %xmm0    # ad + bc -> im temp
    movaps %xmm0, %xmm9   # save im temp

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
    # done
.L_fft_end:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
