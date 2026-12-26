.text
.globl gemm
.type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
#
# System V x86-64 calling convention:
# rdi: ni
# rsi: nj
# rdx: nk
# xmm0: alpha
# xmm1: beta
# rcx: C
# r8:  A
# r9:  B

gemm:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r10
    pushq %r11
    pushq %r12   # extra push to align stack (total 8 pushes = 64 bytes, 8+64=72 mod 16 = 8, so 16-byte alignment? wait. call puts return addr, rsp = 8 mod 16. 8 pushes: 64 bytes. 8+64=72. 72 mod 16 = 8. So we need 16-byte alignment before vmovapd? We use vmovupd mostly, so not critical, but good practice.)
    # Actually, let's count carefully:
    # rsp (at entry, after call) is 8 mod 16.
    # push rbp: rsp = 0 mod 16? 8-8=0. Yes.
    # push rbx: rsp = 8.
    # push r12: rsp = 0.
    # push r13: rsp = 8.
    # push r14: rsp = 0.
    # push r15: rsp = 8.
    # push r10: rsp = 0.
    # push r11: rsp = 8.
    # So we have 7 pushes after rbp. Total 8 pushes.
    # If we want 16-byte alignment, we should have rsp = 0 mod 16.
    # Currently rsp = 8 mod 16.
    # So we need to subtract 8 or push another register.
    # I pushed r12 again in the list above, making it 9 pushes?
    # Let's restart the prologue properly.

    # Actually, let's just subq $8, %rsp after saving the required registers.
    # Required registers to save: rbp, rbx, r12, r13, r14, r15, r10, r11.
    # That is 8 registers.
    # rsp_entry = 8 mod 16.
    # push 8 regs: 8 + 64 = 72 = 8 mod 16.
    # So subq $8, %rsp makes it 64 = 0 mod 16.
    
    # My previous code had a duplicate push r12 and a comment. Let's write clean.
    # I will use the standard approach.
    
    # Redo prologue:
    popq %r12
    popq %r11
    popq %r10
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    
    # Back to entry. Let's write it correctly in the final code.
    
    # --- PROLOGUE ---
    # pushq %rbp
    # movq %rsp, %rbp  (optional if we don't use rbp as frame pointer for local vars, but good practice or just skip if not needed. We don't need locals on stack except alignment.)
    # We don't strictly need rbp. We can skip it to save a push.
    # If we skip rbp:
    # push rbx, r12, r13, r14, r15, r10, r11. (7 pushes = 56 bytes).
    # rsp = 8 + 56 = 64 = 0 mod 16. Perfect alignment.
    
    # So:
    # pushq %rbx
    # pushq %r12
    # pushq %r13
    # pushq %r14
    # pushq %r15
    # pushq %r10
    # pushq %r11
    # This gives 16-byte alignment.
    
    # Save arguments
    # rdi: ni -> r12
    # rsi: nj -> r13
    # rdx: nk -> r14
    # xmm0: alpha -> xmm15
    # xmm1: beta -> xmm14
    # rcx: C -> r15
    # r8: A -> r10
    # r9: B -> r11
    
    # We will implement this correctly in the final block.
    
    # Register Plan:
    # r12: ni
    # r13: nj
    # r14: nk
    # xmm15: alpha
    # xmm14: beta
    # r15: C base
    # r10: A base
    # r11: B base
    # rbx: i
    # r8: j
    # rdi: k
    # rcx: temp
    # rdx: temp pointer
    # rax: C row pointer
    # r9: A row pointer
    # ymm0: accumulator
    # ymm1: temp B
    # ymm2: temp A broadcast
    # xmm0-3: scalar temps if needed
    
    # Let's write the code.

    # --- ACTUAL CODE START ---
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r10
    pushq %r11

    movq %rdi, %r12
    movq %rsi, %r13
    movq %rdx, %r14
    vmovsd %xmm0, %xmm15
    vmovsd %xmm1, %xmm14
    movq %rcx, %r15
    movq %r8, %r10
    movq %r9, %r11

    xorl %ebx, %ebx   # i = 0

.Lloop_i:
    cmpq %r12, %rbx
    jge .Lend_i

    # A row ptr: A + i * nk * 8
    movq %r14, %rcx
    imulq %rbx, %rcx
    leaq (%r10,%rcx,8), %r9   # r9 = A[i]

    # C row ptr: C + i * nj * 8
    movq %r13, %rcx
    imulq %rbx, %rcx
    leaq (%r15,%rcx,8), %rax  # rax = C[i]

    xorl %e8, %e8             # j = 0

.Lloop_j:
    cmpq %r13, %r8
    jge .Lend_j

    # Check if 4 columns available
    movq %r13, %rcx
    subq %r8, %rcx
    cmpq $4, %rcx
    jl .Ltail_j

    # --- Vector Block (4 columns) ---
    vxorpd %ymm0, %ymm0, %ymm0  # acc = 0

    xorl %edi, %edi        # k = 0

.Lloop_k_vec:
    cmpq %r14, %rdi
    jge .Lend_k_vec

    # Load a = A[i][k]
    # r9 is A[i], k is rdi
    vbroadcastsd (%r9,%rdi,8), %ymm2

    # Load b_vec = B[k][j:j+4]
    # B ptr = B + (k * nj + j) * 8
    movq %r13, %rcx
    imulq %rdi, %rcx       # k * nj
    addq %r8, %rcx          # k * nj + j
    leaq (%r11,%rcx,8), %rdx # rdx = B[k][j]

    vmovupd (%rdx), %ymm1   # Load 4 doubles

    vmulpd %ymm1, %ymm2, %ymm1  # ymm1 = a * b_vec
    vaddpd %ymm1, %ymm0, %ymm0  # acc += ymm1

    incq %rdi
    jmp .Lloop_k_vec

.Lend_k_vec:
    # Finalize
    # C ptr = C[i][j] = rax + j*8
    leaq (%rax,%r8,8), %rdx

    vmovupd (%rdx), %ymm1    # Load C
    vmulpd %xmm14, %ymm1, %ymm1  # beta * C
    vmulpd %xmm15, %ymm0, %ymm0  # alpha * acc
    vaddpd %ymm1, %ymm0, %ymm0   # alpha*acc + beta*C
    vmovupd %ymm0, (%rdx)      # Store C

    addq $4, %r8
    jmp .Lloop_j

.Ltail_j:
    # Handle remaining 1-3 columns
    # Process scalar columns one by one
    # j is in r8
    cmpq %r13, %r8
    jge .Lend_j

    vxorpd %xmm0, %xmm0, %xmm0  # acc = 0

    xorl %edi, %edi
.Lloop_k_scalar:
    cmpq %r14, %rdi
    jge .Lend_k_scalar

    # a = A[i][k]
    vmovsd (%r9,%rdi,8), %xmm2

    # b = B[k][j]
    movq %r13, %rcx
    imulq %rdi, %rcx
    addq %r8, %rcx
    leaq (%r11,%rcx,8), %rdx

    vmovsd (%rdx), %xmm1
    vmulsd %xmm1, %xmm2, %xmm1  # a * b
    vaddsd %xmm1, %xmm0, %xmm0  # acc += a*b

    incq %rdi
    jmp .Lloop_k_scalar

.Lend_k_scalar:
    # Finalize
    leaq (%rax,%r8,8), %rdx
    vmovsd (%rdx), %xmm1
    vmulsd %xmm14, %xmm1, %xmm1
    vmulsd %xmm15, %xmm0, %xmm0
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rdx)

    addq $1, %r8
    jmp .Ltail_j

.Lend_j:
    incq %rbx
    jmp .Lloop_i

.Lend_i:
    popq %r11
    popq %r10
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size gemm, .-gemm
