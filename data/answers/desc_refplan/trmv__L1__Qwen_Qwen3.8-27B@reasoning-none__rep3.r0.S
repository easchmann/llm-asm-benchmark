    .text
    .globl trmv
    .type trmv, @function

trmv:
    # rdi = n
    # rsi = L
    # rdx = x
    # rcx = y

    # Save L pointer for each row (we need to recompute base per row)
    # We'll iterate over rows i = 0..n-1
    # For each row, compute sum_{j=0}^{i} L[i*n+j] * x[j], store in y[i]

    mov     r8, rdi          # r8 = n (row count)
    xor     r9, r9           # r9 = i = 0
    lea     r10, [rsi + 0]   # r10 = base pointer to L (we'll advance per row)

    # Precompute: row stride in bytes = 8 * n
    mov     r11, rdi
    shl     r11, 3           # r11 = 8*n

row_loop:
    # i = r9, row pointer = r10
    # We need sum over j=0..i of L[i*n + j] * x[j]
    # Vector part: process 4 at a time while j+4 <= i+1 (i.e., j <= i-3)
    # Then scalar for the remainder.

    mov     rax, r9          # rax = i (number of columns to process = i+1)
    xor     rbx, rbx         # rbx = j = 0
    xorps   ymm0, ymm0       # accumulator = 0

    # Vector loop: process 4 doubles at a time
    # Condition: rbx + 4 <= rax  i.e. rax - rbx >= 4
    vec_loop:
    cmp     rax, r12
    # We need rax - rbx >= 4, i.e., rbx + 4 <= rax
    # Let's use: if (rbx + 4) <= rax then continue
    mov     r12, rbx
    add     r12, 4
    ja      vec_done         # if rbx+4 > rax, done with vector part

    # Load L[i*n + rbx .. rbx+3]
    lea     r13, [r10 + rbx*8]
    vmovaps ymm2, [r13]

    # Load x[rbx .. rbx+3]
    lea     r13, [rdx + rbx*8]
    vmovaps ymm3, [r13]

    # Multiply
    vmulpd  ymm3, ymm2, ymm3

    # Add to accumulator
    vaddpd  ymm0, ymm0, ymm3

    add     rbx, 4
    jmp     vec_loop

vec_done:
    # Horizontal sum of ymm0: 4 partial sums
    # ymm0 = [s0, s1, s2, s3]
    # We want s0+s1+s2+s3

    # Split: get the two halves
    # Use vextractf128 to get upper 128 bits
    vmovaps xmm4, ymm0       # xmm4 = lower half [s0, s1]
    vextractf128 xmm5, ymm0, 1  # xmm5 = upper half [s2, s3]

    # Now add element-wise
    vaddpd  xmm4, xmm4, xmm5  # xmm4 = [s0+s2, s1+s3]

    # Add the two elements of xmm4
    movhlps xmm5, xmm4       # xmm5 = [s1+s3, s1+s3]
    vaddpd  xmm4, xmm4, xmm5  # xmm4 = [s0+s2+(s1+s3), ...] = [total, total]

    # Extract the scalar
    vmovsd  xmm5, xmm4       # get the low double

    # Now process remaining scalar elements: j = rbx to i
    # rbx is already past the vector part, need to go up to r9 (i)
    # Number of remaining elements: r9 - rbx + 1 (if r9 >= rbx)
    # Actually rax = i+1, rbx is the first unprocessed index
    # Remaining: rax - rbx elements, indices rbx, rbx+1, ..., rax-1

    # Move accumulator to a GPR? No, let's keep in xmm5 (xmm4)
    # We'll use xmm4 as the running sum for scalar part

    # Scalar loop
    cmp     rbx, rax
    je      row_end
scalar_loop:
    # Load L[i*n + rbx]
    lea     r13, [r10 + rbx*8]
    vmovsd  xmm6, [r13]

    # Load x[rbx]
    lea     r13, [rdx + rbx*8]
    vmovsd  xmm7, [r13]

    # Multiply
    vmulsd  xmm7, xmm6, xmm7

    # Add to sum
    vaddsd  xmm4, xmm4, xmm7

    inc     rbx
    cmp     rbx, rax
    jl      scalar_loop

row_end:
    # Store y[i] = xmm4 (low double)
    lea     r13, [rcx + r9*8]
    vmovsd  [r13], xmm4

    # Next row
    inc     r9
    cmp     r9, r8
    jl      row_loop

    vzeroupper
    ret

    .size trmv, .-trmv
