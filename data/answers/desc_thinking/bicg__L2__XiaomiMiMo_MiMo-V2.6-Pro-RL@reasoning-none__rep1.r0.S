.text
.globl bicg
bicg:
    # Arguments: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, 8(%rsp)=r
    
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Map arguments to registers:
    movq %rdi, %rbx      # m
    movq %rsi, %r12      # n
    movq %rdx, %r13      # A
    movq %rcx, %r14      # s
    movq %r8,  %r15      # q
    # %r9 is already p
    
    # 1. Zero out s
    xorq %rcx, %rcx
zero_s:
    cmpq %rbx, %rcx
    jge zero_q
    vmovsd (%r14, %rcx, 8), %xmm0
    vxorpd %xmm1, %xmm1, %xmm1
    vmovsd %xmm1, (%r14, %rcx, 8)
    incq %rcx
    jmp zero_s

zero_q:
    xorq %rcx, %rcx
zero_q_loop:
    cmpq %r12, %rcx
    jge start_loop
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r15, %rcx, 8)
    incq %rcx
    jmp zero_q_loop

start_loop:
    xorq %r11, %r11      # i = 0
loop_i:
    cmpq %r12, %r11
    jge done

    # Load r[i]. Note r is at 8(%rsp) on entry, but we pushed 5 registers (40 bytes).
    # Stack offset is 8(%rsp_entry) = 48(%rsp_curr).
    vmovsd 48(%rsp, %r11, 8), %xmm15 # r[i]

    # Zero accumulator for q[i]
    vxorpd %xmm14, %xmm14, %xmm14

    # Address of A[i][0]
    movq %r11, %rcx
    imulq %rbx, %rcx
    leaq (%r13, %rcx, 8), %r10 # A_row

    xorq %rcx, %rcx      # j = 0
loop_j:
    cmpq %rbx, %rcx
    jge inner_done

    vmovsd (%r10, %rcx, 8), %xmm0   # A[i][j]
    vmovsd (%r9, %rcx, 8), %xmm1    # p[j]

    # s[j] += A[i][j] * r[i]
    vmulsd %xmm0, %xmm15, %xmm2
    vaddsd (%r14, %rcx, 8), %xmm2, %xmm2
    vmovsd %xmm2, (%r14, %rcx, 8)

    # q[i] += A[i][j] * p[j]
    vmulsd %xmm0, %xmm1, %xmm2
    vaddsd %xmm14, %xmm2, %xmm14

    incq %rcx
    jmp loop_j

inner_done:
    vmovsd %xmm14, (%r15, %r11, 8)
    
    incq %r11
    jmp loop_i

done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
