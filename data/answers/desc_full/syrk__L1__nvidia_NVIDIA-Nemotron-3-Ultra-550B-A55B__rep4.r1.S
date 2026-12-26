.section .text
.globl syrk
.type syrk, @function
syrk:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments per System V ABI:
    # RDI=n, RSI=m, XMM0=alpha, XMM1=beta, RDX=C, RCX=A
    movq %rdi, %rbx          # n
    movq %rsi, %rbp          # m
    movq %rdx, %r12          # C
    movq %rcx, %r13          # A

    # Keep alpha/beta in XMM0/XMM1 for scalar ops
    # No need to broadcast to YMM since we only use scalar mul at the end

    # Outer loop over i (0 to n-1)
    xorq %r14, %r14          # i = 0
.loop_i:
    cmpq %r14, %rbx
    jge .end_i

    # Compute pointer to row i of A: Ai = A + i*m*8
    movq %r14, %rax
    imulq %rbp, %rax         # i * m
    leaq (%r13,%rax,8), %rsi # Ai (row i of A)

    # Inner loop over j from 0 to i
    xorq %r15, %r15          # j = 0
.loop_j:
    cmpq %r15, %r14
    jg .end_j

    # Compute pointer to row j of A: Aj = A + j*m*8
    movq %r15, %rax
    imulq %rbp, %rax         # j * m
    leaq (%r13,%rax,8), %rdi # Aj (row j of A)

    # Dot product of Ai and Aj (length m)
    # Use YMM2 for vector accumulation (4 doubles)
    vxorpd %ymm2, %ymm2, %ymm2   # clear vector accumulator

    xorq %rax, %rax          # k = 0
    movq %rbp, %rcx
    shrq $2, %rcx            # rcx = m / 4 (number of vector iterations)
    testq %rcx, %rcx
    jz .scalar_loop          # if m < 4, skip vector loop

.vector_k_loop:
    vmovupd (%rsi,%rax,8), %ymm3   # load 4 doubles from Ai
    vmovupd (%rdi,%rax,8), %ymm4   # load 4 doubles from Aj
    vmulpd %ymm4, %ymm3, %ymm3     # multiply pairs
    vaddpd %ymm3, %ymm2, %ymm2     # accumulate in ymm2
    addq $4, %rax
    decq %rcx
    jnz .vector_k_loop

    # Horizontal sum of ymm2 (4 partial sums) -> xmm2 (scalar)
    # ymm2 = [s0, s1, s2, s3]
    vextractf128 $1, %ymm2, %xmm3  # xmm3 = [s2, s3]
    vaddpd %xmm3, %xmm2, %xmm2     # xmm2 = [s0+s2, s1+s3]
    vhaddpd %xmm2, %xmm2, %xmm2    # xmm2[63:0] = (s0+s2)+(s1+s3) = total sum

.scalar_loop:
    # Scalar remainder loop for k = rax to m-1
    cmpq %rax, %rbp
    jge .dot_done
    vmovsd (%rsi,%rax,8), %xmm3    # load Ai[k]
    vmovsd (%rdi,%rax,8), %xmm4    # load Aj[k]
    vmulsd %xmm4, %xmm3, %xmm3     # multiply
    vaddsd %xmm3, %xmm2, %xmm2     # accumulate into scalar xmm2 (low 64 bits)
    incq %rax
    jmp .scalar_loop

.dot_done:
    # Compute C index: i*n + j
    movq %r14, %rax
    imulq %rbx, %rax         # i * n
    addq %r15, %rax          # + j

    # Load C[i][j]
    vmovsd (%r12,%rax,8), %xmm3

    # Compute beta * C[i][j] + alpha * dot
    # xmm0 = alpha, xmm1 = beta, xmm2 = dot (low 64), xmm3 = C_ij
    vmulsd %xmm1, %xmm3, %xmm3   # xmm3 = beta * C_ij
    vmulsd %xmm0, %xmm2, %xmm2   # xmm2 = alpha * dot
    vaddsd %xmm3, %xmm2, %xmm2   # xmm2 = result

    # Store back to C[i][j]
    vmovsd %xmm2, (%r12,%rax,8)

    # Next j
    incq %r15
    jmp .loop_j

.end_j:
    # Next i
    incq %r14
    jmp .loop_i

.end_i:
    # Clean up YMM state to avoid AVX-SSE transition penalty
    vzeroupper

    # Epilogue: restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size syrk, .-syrk
