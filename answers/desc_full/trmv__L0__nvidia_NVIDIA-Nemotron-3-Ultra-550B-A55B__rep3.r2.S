.section .text
.globl trmv
.type trmv, @function
trmv:
    # System V AMD64 calling convention:
    # rdi = n, rsi = L, rdx = x, rcx = y

    mov     %rdi, %r10            # r10 = n
    test    %r10, %r10
    jle     .Ldone                # n >= 1 per spec, but guard anyway

    lea     (,%r10,8), %r11       # r11 = row_stride = n * 8 (bytes)
    mov     %rsi, %r8             # r8 = current_row = L
    xor     %r9, %r9              # r9 = i = 0

.Lloop_i:
    xorpd   %xmm0, %xmm0          # vector accumulator (2 doubles) = 0
    xorpd   %xmm2, %xmm2          # scalar accumulator (low 64 bits) = 0
    xor     %rdi, %rdi            # rdi = j = 0

    # vec_cnt = (i + 1) / 2  (number of full 2-element vectors)
    mov     %r9, %rax
    inc     %rax
    shr     $1, %rax
    test    %rax, %rax
    jz      .Lscalar_loop         # no full vectors for this row

.Lvector_loop:
    movupd  (%r8,%rdi,8), %xmm1   # load 2 doubles from L[i, j..j+1]
    movupd  (%rdx,%rdi,8), %xmm3  # load 2 doubles from x[j..j+1]
    mulpd   %xmm3, %xmm1          # element-wise multiply
    addpd   %xmm1, %xmm0          # accumulate in vector accumulator
    add     $2, %rdi              # j += 2
    dec     %rax
    jnz     .Lvector_loop

    # Reduce xmm0 (two partial sums) to a single scalar in xmm2
    movhlps %xmm0, %xmm1          # high 64 bits of xmm0 -> low 64 bits of xmm1
    addsd   %xmm1, %xmm0          # add high to low -> sum in low 64 bits of xmm0
    movapd  %xmm0, %xmm2          # xmm2 = scalar sum (copy whole xmm0, low 64 bits used)

.Lscalar_loop:
    cmp     %rdi, %r9
    jg      .Lstore_result        # if j > i, remainder done
    movsd   (%r8,%rdi,8), %xmm1   # L[i, j]
    mulsd   (%rdx,%rdi,8), %xmm1  # * x[j]
    addsd   %xmm1, %xmm2          # accumulate
    inc     %rdi
    jmp     .Lscalar_loop

.Lstore_result:
    movsd   %xmm2, (%rcx,%r9,8)   # y[i] = sum

    inc     %r9                   # i++
    add     %r11, %r8             # current_row += row_stride
    cmp     %r9, %r10
    jl      .Lloop_i

.Ldone:
    ret

.size trmv, .-trmv
