.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # RDI = n, RSI = a, RDX = out
    xor     rax, rax            # running sum s = 0
    mov     rcx, rdi            # rcx = n
    shr     rcx, 1              # rcx = n / 2 (number of 2-element chunks)
    test    rcx, rcx
    jz      .Lremainder         # if n < 2, skip vector loop

.Lloop:
    vmovdqu xmm0, [rsi]         # load 2 elements from a
    vmovq   xmm1, rax           # broadcast running sum to low 64 bits of xmm1
    vpaddq  xmm0, xmm0, xmm1    # add running sum to first element
    vmovdqa xmm2, xmm0          # copy for scan
    vpsrldq xmm2, xmm2, 8       # shift right by 8 bytes -> [0, xmm0[0]]
    vpaddq  xmm0, xmm0, xmm2    # inclusive scan: xmm0 = [s+a0, s+a0+a1]
    vmovdqu [rdx], xmm0         # store 2 results to out
    vpextrq rax, xmm0, 1        # extract new running sum (high 64 bits)
    add     rsi, 16             # advance a pointer
    add     rdx, 16             # advance out pointer
    dec     rcx
    jnz     .Lloop

.Lremainder:
    test    rdi, 1              # check if n is odd
    jz      .Ldone
    add     rax, [rsi]          # process last element: s += a[last]
    mov     [rdx], rax          # store final prefix sum

.Ldone:
    ret
