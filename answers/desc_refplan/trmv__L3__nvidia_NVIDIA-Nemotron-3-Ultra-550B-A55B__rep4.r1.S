.text
.globl trmv
.type trmv, @function

trmv:
    /* 
     * System V calling convention:
     *   %rdi = n
     *   %rsi = L (row-major n x n matrix, lower triangle used)
     *   %rdx = x (input vector)
     *   %rcx = y (output vector)
     */
    mov     %rdi, %r10            # %r10 = n
    mov     %r10, %r11
    shl     $3, %r11              # %r11 = 8*n (row stride in bytes)
    xor     %r8, %r8              # %r8 = i (row index)

.outer_loop:
    vxorpd  %ymm0, %ymm0, %ymm0   # clear vector accumulator

    mov     %r8, %rdi
    inc     %rdi                  # %rdi = i+1 (number of valid elements in this row)
    mov     %rdi, %rax
    and     $-4, %rax             # %rax = (i+1) rounded down to multiple of 4
    test    %rax, %rax
    jz      .scalar_part          # no full vector chunks

    xor     %r9, %r9              # %r9 = j (column index)

.vector_loop:
    vmovupd (%rsi,%r9,8), %ymm1   # load 4 elements from L row
    vmovupd (%rdx,%r9,8), %ymm2   # load 4 elements from x
    vmulpd  %ymm1, %ymm2, %ymm1   # multiply
    vaddpd  %ymm0, %ymm1, %ymm0   # accumulate
    add     $4, %r9
    cmp     %rax, %r9
    jl      .vector_loop

.scalar_part:
    /* Reduce %ymm0 (4 partial sums) to a single scalar in %xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   # %xmm0[0] = %xmm0[1] = total sum

    /* Handle remaining 0..3 elements (j from rax to i) */
    mov     %rdi, %rax            # %rax = i+1 (loop bound)
.scalar_loop:
    cmp     %rax, %r9
    jge     .store_result
    vmovsd  (%rsi,%r9,8), %xmm1
    vmovsd  (%rdx,%r9,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %r9
    jmp     .scalar_loop

.store_result:
    vmovsd  %xmm0, (%rcx,%r8,8)   # y[i] = sum
    add     %r11, %rsi            # advance to next row of L
    inc     %r8
    cmp     %r10, %r8
    jl      .outer_loop

    vzeroupper
    ret

.size trmv, .-trmv
