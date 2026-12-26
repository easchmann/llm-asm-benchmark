    .text
    .globl  fft
    .type   fft, @function

# void fft(long n, const double *tw, const double *x, double *y)
# rdi = n, rsi = tw, rdx = x, rcx = y

fft:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp              # alignment

    mov     %rdi, %r8             # n
    mov     %rsi, %r9             # tw
    mov     %rdx, %r10            # x
    mov     %rcx, %r11            # y

    # If n == 1, just copy x[0] to y[0]
    cmp     $1, %r8
    jne     .Lsize_gt_1
    movsd   (%r10), %xmm0
    movsd   %xmm0, (%r11)
    movsd   8(%r10), %xmm0
    movsd   %xmm0, 8(%r11)
    jmp     .Ldone

.Lsize_gt_1:
    # Copy x into y first, as the iterative transform overwrites the buffer.
    # We'll process in-place on y.
    lea     (%r10), %rsi
    lea     (%r11), %rdi
    mov     %r8, %rcx
    shl     $4, %rcx              # 16 bytes per complex = 2 doubles
    rep movsb

    # Bit-reversal permutation on y
    mov     %r8, %rcx             # n
    xor     %rax, %rax            # i = 0
.Lbit_reverse:
    cmp     %rcx, %rax
    jge     .Lbit_reverse_done
    # j = bit reverse of i (n bits)
    mov     %rax, %rdx
    mov     %rcx, %rsi
    shr     $1, %rsi              # n/2
    mov     $0, %rdi              # j = 0
.Lrev_loop:
    test    $1, %rdx
    jz      .Lbit_zero
    add     %rsi, %rdi
.Lbit_zero:
    shr     %rdx
    shr     %rsi
    test    %rsi, %rsi
    jnz     .Lrev_loop
    # if j > i, swap elements i and j
    cmp     %rdi, %rax
    jge     .Lno_swap
    # swap complex at y[2*i] and y[2*j]
    lea     (%r11,%rax,16), %rsi   # &y[i]
    lea     (%r11,%rdi,16), %rdx   # &y[j]
    movupd  (%rsi), %xmm0
    movupd  (%rdx), %xmm1
    movupd  %xmm1, (%rsi)
    movupd  %xmm0, (%rdx)
.Lno_swap:
    inc     %rax
    jmp     .Lbit_reverse
.Lbit_reverse_done:

    # FFT butterflies: size = 2, 4, 8, ..., n
    mov     $2, %r12              # size = 2
.Lfft_size_loop:
    cmp     %r8, %r12
    jg      .Lfft_done

    # half = size/2
    mov     %r12, %r13
    shr     $1, %r13              # half = size/2

    # For each block start = 0; start < n; start += size
    xor     %r14, %r14            # start = 0
.Lblock_loop:
    # For j = 0; j < half; j++
    xor     %r15, %r15            # j = 0
.Lbutterfly_loop:
    # twiddle index = j * (n / size)
    mov     %r8, %rax
    xor     %rdx, %rdx
    div     %r12                  # rax = n/size, rdx=0
    imul    %r15, %rax            # index into tw
    lea     (%r9,%rax,16), %rbx   # &tw[j*(n/size)]

    # a = y[start + j]
    lea     (%r14,%r15), %rax
    shl     $4, %rax
    add     %r11, %rax
    movupd  (%rax), %xmm0         # a (real, imag)

    # b = y[start + half + j]
    lea     (%r14,%r13), %rcx
    add     %r15, %rcx
    shl     $4, %rcx
    add     %r11, %rcx
    movupd  (%rcx), %xmm1         # b (real, imag)

    # twiddle = tw[index]
    movupd  (%rbx), %xmm2         # tw (cos, -sin)

    # Complex multiply b * tw
    # b = [br, bi], tw = [tr, ti]
    # result = [br*tr - bi*ti, br*ti + bi*tr]
    movapd  %xmm1, %xmm3          # b
    movapd  %xmm2, %xmm4          # tw

    # Compute cross products
    vpermilpd $0x31, %xmm3, %xmm5 # [bi, br]
    vpermilpd $0x31, %xmm4, %xmm6 # [ti, tr]
    vmulpd  %xmm5, %xmm4, %xmm7   # [bi*tr, br*ti]
    vmulpd  %xmm6, %xmm3, %xmm8   # [br*ti, bi*tr]

    # Now compute result:
    # real = br*tr - bi*ti
    # imag = br*ti + bi*tr
    vshufpd $0x1, %xmm1, %xmm1, %xmm9   # [bi, br]
    vmulpd  %xmm2, %xmm1, %xmm10        # [br*tr, bi*ti]
    vpermilpd $0x1, %xmm10, %xmm11      # [bi*ti, br*tr]
    vsubpd  %xmm11, %xmm10, %xmm12      # [br*tr - bi*ti, bi*ti - br*tr] -> not right

    # Use scalar approach for clarity
    movsd   %xmm1, %xmm0          # br
    unpckhpd %xmm1, %xmm1         # bi
    movsd   %xmm2, %xmm3          # tr
    unpckhpd %xmm2, %xmm2         # ti

    movapd  %xmm1, %xmm4          # bi
    mulsd   %xmm2, %xmm4          # bi*ti
    movapd  %xmm0, %xmm5          # br
    mulsd   %xmm3, %xmm5          # br*tr
    subsd   %xmm4, %xmm5          # real = br*tr - bi*ti

    movapd  %xmm0, %xmm6          # br
    mulsd   %xmm2, %xmm6          # br*ti
    movapd  %xmm1, %xmm7          # bi
    mulsd   %xmm3, %xmm7          # bi*tr
    addsd   %xmm7, %xmm6          # imag = br*ti + bi*tr

    # Result b*tw = [xmm5, xmm6]
    movlhps %xmm6, %xmm5          # xmm5 = [real, imag]

    # Now compute a + b*tw and a - b*tw
    movupd  (%rax), %xmm6         # a again
    movapd  %xmm5, %xmm7          # b*tw

    movapd  %xmm6, %xmm0          # a
    addpd   %xmm7, %xmm0          # a + b*tw
    movapd  %xmm6, %xmm1          # a
    subpd   %xmm7, %xmm1          # a - b*tw

    # Store results
    movupd  %xmm0, (%rax)         # y[start+j] = a + b*tw
    movupd  %xmm1, (%rcx)         # y[start+half+j] = a - b*tw

    # Next j
    inc     %r15
    cmp     %r13, %r15
    jl      .Lbutterfly_loop

    # Next block
    add     %r12, %r14
    cmp     %r8, %r14
    jl      .Lblock_loop

    # size *= 2
    shl     $1, %r12
    jmp     .Lfft_size_loop

.Lfft_done:
.Ldone:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   fft, .-fft
