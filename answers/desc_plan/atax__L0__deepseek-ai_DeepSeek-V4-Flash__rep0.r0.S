    .text
    .globl atax
    .type atax, @function

atax:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp          # align stack to 16 bytes (pushq * 5 => 40, add 8 => 48, still 16-aligned)

    # Move arguments to callee-saved registers
    movq %rdi, %rbx        # rbx = m
    movq %rsi, %r12        # r12 = n
    movq %rdx, %r13        # r13 = A base
    movq %rcx, %r14        # r14 = x base
    movq %r8,  %r15        # r15 = y base
    # r9 = tmp base (keep in original register? We will need it; keep in r9 for now)
    # But r9 may be clobbered; better move it to another saved reg.
    # We'll use rdx as tmp pointer after saving to stack? Simpler: keep in r9 but save original on stack.
    # Actually r9 is caller-saved, but we can keep it – but we might overwrite. Let's store it in rdi (after saving m) 
    # but rdi is volatile. Let's just keep tmp pointer in another callee-saved: we have rbx,m; r12,n; r13,A; r14,x; r15,y. Only one left? We used all 5 callee-saved. r9 is not saved. We must save tmp as well.
    # We'll use rbp as temporary? rbp is callee-saved but we didn't push it. We need a register for tmp index.
    # Better: save tmp base at top of stack. We'll push it or save to a stack slot.

    # Save tmp pointer to stack to free a register
    pushq %r9               # tmp base on stack (now rsp points to it)
    # Now we have %rax,%rcx,%rdx,%rsi,%rdi,%r8,%r9,%r10,%r11 as scratch
    # But we need m,n,A,x,y in stable regs; we have them in rbx,r12,r13,r14,r15. 
    # Good.

    # Step A: zero y[0..n-1]
    movq %r12, %rcx        # rcx = n (loop counter)
    xorl %eax, %eax        # zero
    vxorps %ymm0, %ymm0, %ymm0   # ymm0 = 0.0
    leaq (%r15), %rdi      # rdi = y base
    testq %rcx, %rcx
    jz .Lzero_done
    # Vector loop: 4 doubles at a time
    movq %rcx, %rsi
    shrq $2, %rsi          # rsi = n/4
    testq %rsi, %rsi
    jz .Lzero_scalar
.Lzero_vec:
    vmovupd %ymm0, (%rdi)
    addq $32, %rdi
    decq %rsi
    jnz .Lzero_vec
    # Remainder
.Lzero_scalar:
    movq %rcx, %rsi
    andq $3, %rsi
    testq %rsi, %rsi
    jz .Lzero_done
.Lzero_rem:
    movsd %xmm0, (%rdi)
    addq $8, %rdi
    decq %rsi
    jnz .Lzero_rem
.Lzero_done:

    # Step B: main i-loop
    movq %rbx, %rcx        # rcx = i = 0
    xorl %eax, %eax        # i = 0, but we'll use rax as i counter
    xorl %r8d, %r8d        # r8 = i (use r8 since we saved y pointer) – but we need i; let's use r8 as i.
    # Actually r8 is caller-saved but we already moved y to r15. Use r8 as i.
    xorl %r8d, %r8d        # i = 0
.Li_loop:
    cmpq %rbx, %r8         # i < m?
    jge .Li_done

    # Compute row pointer: A + i*n*8
    movq %r8, %rax         # rax = i
    imulq %r12, %rax       # rax = i*n
    shlq $3, %rax          # rax = i*n*8
    leaq (%r13,%rax), %rdi # rdi = row_ptr = A + i*n*8

    # tmp[i] = 0.0
    # get tmp pointer from stack slot
    movq 0(%rsp), %rsi     # rsi = tmp base
    vxorps %ymm0, %ymm0, %ymm0
    movsd %xmm0, (%rsi,%r8,8)   # tmp[i]=0

    # Inner loop for tmp[i] += A[i][j] * x[j]   (j=0..n-1)
    # We'll vectorize if n>=4
    movq %r12, %rcx        # rcx = n
    xorl %r10d, %r10d      # j = 0
    vxorps %ymm1, %ymm1, %ymm1   # ymm1 = accumulator for tmp[i]

    # vector part: for j=0; j<n-3; j+=4
    movq %rcx, %r9
    shrq $2, %r9           # r9 = n/4
    testq %r9, %r9
    jz .Ltmp_scalar

.Ltmp_vec:
    vmovupd (%rdi,%r10,8), %ymm2   # load A[i][j..j+3]
    vmovupd (%r14,%r10,8), %ymm3   # load x[j..j+3]
    vfmadd231pd %ymm2, %ymm3, %ymm1 # ymm1 += ymm2*ymm3
    addq $4, %r10
    decq %r9
    jnz .Ltmp_vec

    # horizontal reduction of ymm1 to scalar
    vextractf128 $1, %ymm1, %xmm4   # xmm4 = high half
    vaddpd %xmm4, %xmm1, %xmm1      # xmm1 += xmm4 (now low 128)
    vmovddup %xmm1, %xmm5           # xmm5 = [xmm1[0],xmm1[0]]
    vaddpd %xmm5, %xmm1, %xmm1      # xmm1[0] = sum of all four
    vmovsd %xmm1, 0(%rsi,%r8,8)     # store to tmp[i] (partial accumulation)

    # scalar remainder
.Ltmp_scalar:
    movq %rcx, %r9
    andq $3, %r9
    testq %r9, %r9
    jz .Ltmp_done
.Ltmp_rem:
    movsd (%rdi,%r10,8), %xmm2
    movsd (%r14,%r10,8), %xmm3
    mulsd %xmm3, %xmm2
    addsd 0(%rsi,%r8,8), %xmm2   # tmp[i] += ...
    movsd %xmm2, 0(%rsi,%r8,8)
    incq %r10
    decq %r9
    jnz .Ltmp_rem
.Ltmp_done:

    # Now inner loop for y[j] += A[i][j] * tmp[i]
    # Load tmp[i] scalar broadcast
    movsd 0(%rsi,%r8,8), %xmm0
    vbroadcastsd %xmm0, %ymm5   # ymm5 = tmp[i] in all lanes

    movq %r12, %rcx        # rcx = n
    xorl %r10d, %r10d      # j = 0
    # vector part
    movq %rcx, %r9
    shrq $2, %r9
    testq %r9, %r9
    jz .Ly_scalar
.Ly_vec:
    vmovupd (%r15,%r10,8), %ymm6     # y[j..j+3]
    vmovupd (%rdi,%r10,8), %ymm7     # A[i][j..j+3]
    vfmadd231pd %ymm5, %ymm7, %ymm6  # y += tmp[i]*A
    vmovupd %ymm6, (%r15,%r10,8)
    addq $4, %r10
    decq %r9
    jnz .Ly_vec

.Ly_scalar:
    movq %rcx, %r9
    andq $3, %r9
    testq %r9, %r9
    jz .Ly_done
.Ly_rem:
    movsd (%r15,%r10,8), %xmm1
    movsd (%rdi,%r10,8), %xmm2
    mulsd %xmm0, %xmm2     # tmp[i]*A[i][j]
    addsd %xmm2, %xmm1
    movsd %xmm1, (%r15,%r10,8)
    incq %r10
    decq %r9
    jnz .Ly_rem
.Ly_done:

    # next i
    incq %r8
    jmp .Li_loop
.Li_done:

    # restore stack and registers
    addq $8, %rsp          # remove saved tmp pointer
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size atax, .-atax
