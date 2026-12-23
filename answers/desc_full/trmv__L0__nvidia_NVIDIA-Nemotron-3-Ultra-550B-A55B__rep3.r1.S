.section .text
.globl trmv
.type trmv, @function
trmv:
    # System V AMD64 calling convention:
    # rdi = n, rsi = L, rdx = x, rcx = y
    mov     %rdi, %r10            # r10 = n
    test    %r10, %r10
    jle     .Ldone                # n >= 1 per spec, but guard anyway

    lea     (,%rdi,8), %r11       # r11 = row_stride = n * 8 (bytes)
    mov     %rsi, %r8             # r8 = current_row = L
    xor     %r9, %r9              # r9 = i = 0

.Lloop_i:
    vxorpd  %ymm0, %ymm0, %ymm0   # vector accumulator = 0
    vxorpd  %xmm3, %xmm3, %xmm3   # scalar accumulator = 0
    xor     %rdi, %rdi            # rdi = j = 0

    # cnt = (i + 1) / 4  (number of full 4-element vectors)
    mov     %r9, %rax
    inc     %rax
    shr     $2, %rax
    test    %rax, %rax
    jz      .Lscalar_loop         # no full vectors for this row

.Lvector_loop:
    vmovupd (%r8,%rdi,8), %ymm1   # load 4 doubles from L[i, j..j+3]
    vmovupd (%rdx,%rdi,8), %ymm2  # load 4 doubles from x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1   # element-wise multiply
    vaddpd  %ymm1, %ymm0, %ymm0   # accumulate
    add     $4, %rdi              # j += 4
    dec     %rax
    jnz     .Lvector_loop

    # Reduce ymm0 (4 partial sums) to a single scalar in xmm3
    vextractf128 $1, %ymm0, %xmm1  # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0    # add high to low (2 doubles)
    vhaddpd %xmm0, %xmm0, %xmm0    # horizontal add -> sum in low 64 bits
    vmovapd %xmm0, %xmm3           # xmm3 = vector sum (copy whole xmm0)

.Lscalar_loop:
    cmp     %rdi, %r9
    jg      .Lstore_result         # if j > i, remainder done
    movsd   (%r8,%rdi,8), %xmm1    # L[i, j]
    mulsd   (%rdx,%rdi,8), %xmm1   # * x[j]
    addsd   %xmm1, %xmm3           # accumulate
    inc     %rdi
    jmp     .Lscalar_loop

.Lstore_result:
    movsd   %xmm3, (%rcx,%r9,8)    # y[i] = sum

    inc     %r9                    # i++
    add     %r11, %r8              # current_row += row_stride
    cmp     %r9, %r10
    jl      .Lloop_i

.Ldone:
    vzeroupper                     # clean AVX/SSE transition
    ret

.size trmv, .-trmv
