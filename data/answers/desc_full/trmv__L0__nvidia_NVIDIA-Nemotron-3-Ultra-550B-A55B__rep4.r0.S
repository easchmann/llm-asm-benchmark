.section .text
.global trmv
.type trmv, @function

trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    mov     %rdi, %r10          # r10 = n
    mov     %rsi, %r11          # r11 = L (base)
    mov     %rdx, %r8           # r8  = x
    # rcx = y (already in place)

    test    %r10, %r10
    jle     .Ldone              # n <= 0 (should not happen per spec)

    mov     %r10, %rdx
    shl     $3, %rdx            # rdx = stride = n * 8 (bytes)
    mov     %r11, %r9           # r9 = row_ptr = L
    xor     %rax, %rax          # rax = i = 0

.Louter_loop:
    cmp     %r10, %rax
    jge     .Ldone              # if i >= n, done

    vxorpd  %ymm0, %ymm0, %ymm0 # clear vector accumulator

    # Compute number of full vector iterations: (i+1)/4
    lea     1(%rax), %rsi       # rsi = i + 1
    shr     $2, %rsi            # rsi = (i+1) / 4
    xor     %rdi, %rdi          # rdi = j = 0
    test    %rsi, %rsi
    jz      .Lhorizontal_sum    # no vector iterations

.Lvector_loop:
    vmovupd (%r9,%rdi,8), %ymm1         # load 4 doubles from L row
    vmovupd (%r8,%rdi,8), %ymm2         # load 4 doubles from x
    vfmadd231pd %ymm1, %ymm2, %ymm0     # ymm0 += ymm1 * ymm2
    add     $4, %rdi
    dec     %rsi
    jnz     .Lvector_loop

.Lhorizontal_sum:
    # Horizontal sum of ymm0 -> xmm0 (low 64 bits)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # xmm0 now holds the sum of the vector part in its low 64 bits

.Lscalar_loop:
    cmp     %rax, %rdi
    jg      .Lstore_result    # if j > i, scalar loop done

    vmovsd  (%r9,%rdi,8), %xmm1           # load L[i*n + j]
    vmulsd  (%r8,%rdi,8), %xmm1, %xmm1    # multiply by x[j]
    vaddsd  %xmm1, %xmm0, %xmm0           # accumulate
    inc     %rdi
    jmp     .Lscalar_loop

.Lstore_result:
    vmovsd  %xmm0, (%rcx,%rax,8)          # store y[i]

    add     %rdx, %r9                     # row_ptr += stride
    inc     %rax                          # i++
    jmp     .Louter_loop

.Ldone:
    vzeroupper
    ret

.size trmv, .-trmv
