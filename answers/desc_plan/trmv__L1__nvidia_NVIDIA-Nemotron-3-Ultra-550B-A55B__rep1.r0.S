.text
.globl trmv
.type trmv, @function

trmv:
    /* ------------------------------------------------------------
     * Register setup (System V AMD64 ABI)
     * On entry:
     *   RDI = n
     *   RSI = L (matrix base)
     *   RDX = x (input vector)
     *   RCX = y (output vector)
     * ------------------------------------------------------------ */
    mov     %rsi, %r9          # R9 = row_ptr = L
    mov     %rdx, %r11         # R11 = x_base = x
    mov     %rcx, %r10         # R10 = y_ptr  = y
    mov     %rdi, %rsi         # RSI = n (loop bound)
    imul    $8, %rdi           # RDI = stride = n * 8 (bytes)
    xor     %r8, %r8           # R8  = i = 0

outer_loop:
    cmp     %r8, %rsi
    jge     done               # if i >= n, exit

    /* --- Clear accumulators --- */
    vxorpd  %ymm0, %ymm0, %ymm0   # vector accumulator = 0
    vxorpd  %xmm3, %xmm3, %xmm3   # scalar accumulator = 0

    /* --- Inner loop: vectorized part (4 doubles per iteration) --- */
    xor     %rax, %rax       # RAX = j = 0
    lea     -3(%r8), %rdx    # RDX = vec_limit = i - 3
    cmp     %rax, %rdx
    jl      vector_done      # if vec_limit < 0 (i < 3), skip vector loop

vector_loop:
    vmovupd (%r9,%rax,8), %ymm1      # load 4 elements of L row
    vmovupd (%r11,%rax,8), %ymm2     # load 4 elements of x
    vmulpd  %ymm2, %ymm1, %ymm1      # element-wise multiply
    vaddpd  %ymm1, %ymm0, %ymm0      # accumulate
    add     $4, %rax                 # j += 4
    cmp     %rax, %rdx
    jge     vector_loop              # while j <= vec_limit

vector_done:
    /* --- Inner loop: scalar remainder --- */
    cmp     %r8, %rax
    jg      scalar_done              # if j > i, no remainder

scalar_loop:
    vmovsd  (%r9,%rax,8), %xmm4      # load L[i][j]
    vmovsd  (%r11,%rax,8), %xmm5     # load x[j]
    vmulsd  %xmm5, %xmm4, %xmm4      # multiply
    vaddsd  %xmm4, %xmm3, %xmm3      # scalar accumulate
    inc     %rax                     # j++
    cmp     %r8, %rax
    jle     scalar_loop              # while j <= i

scalar_done:
    /* --- Horizontal reduction of vector accumulator --- */
    vextractf128 $1, %ymm0, %xmm4    # high 128 bits -> xmm4
    vaddpd  %xmm4, %xmm0, %xmm0      # add high to low (now 2 partial sums)
    vhaddpd %xmm0, %xmm0, %xmm0      # horizontal add -> both lanes = sum of 4
    vaddsd  %xmm3, %xmm0, %xmm0      # add scalar remainder
    vmovsd  %xmm0, (%r10)            # store y[i]

    /* --- Advance to next row --- */
    add     %rdi, %r9                # row_ptr += stride
    add     $8, %r10                 # y_ptr   += 8
    inc     %r8                      # i++
    jmp     outer_loop

done:
    vzeroupper
    ret

.size trmv, .-trmv
