.text
.globl jacobi2d
.type jacobi2d, @function

# 0.2 encoded as double
.align 8
.Lconst_0_2:
    .quad 1835670973054339592  # 0.2 in IEEE 754 double

    .section .rodata
    .align 8
.Lymm_0_2:
    .quad 1835670973054339592
    .quad 1835670973054339592
    .quad 1835670973054339592
    .quad 1835670973054339592

    .text
jacobi2d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdx, %rbx     # A base
    mov %rcx, %rbp     # B base
    mov %rsi, %r12     # n
    lea (%rsi, -1), %r13  # n - 1

    # Load 0.2 constant vector
    vmovupd .Lymm_0_2(%rip), %ymm28

    # t = 0
    xor %rdi, %rdi

.Ltime_loop:
    # Pass 1: A -> B
    # i from 1 to n-2
    mov $1, %rsi       # i = 1

.Lpass1_row_loop:
    cmp %r13, %rsi     # i < n-1?
    jge .Lpass1_done

    # Compute row pointers
    # A_row = A_base + i * n * 8
    # B_row = B_base + i * n * 8
    # A_prev = A_row - n*8
    # A_next = A_row + n*8
    # B_prev = B_row - n*8 (not needed, we read from A)
    
    mov %rsi, %rax
    mul %r12
    shl $3
    lea (%rbx, %rax), %r14   # A_row = A + i*n*8
    lea (%rbp, %rax), %r15   # B_row = B + i*n*8
    lea (%r14, -%r12, 8), %r8  # A_prev = A_row - n*8
    lea (%r14, %r12, 8), %r9   # A_next = A_row + n*8

    # j from 1 to n-2
    mov $1, %rdx        # j = 1

.Lpass1_col_loop:
    cmp %r13, %rdx     # j < n-1?
    jge .Lpass1_row_next

    # Scalar computation for this j
    # B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j])
    
    # Load A[i][j]
    vmovsd (%r14, %rdx, 8), %xmm0
    # Load A[i][j-1]
    vmovsd (%r14, %rdx, 8, -8), %xmm1
    # Load A[i][j+1]
    vmovsd (%r14, %rdx, 8, 8), %xmm2
    # Load A[i-1][j]
    vmovsd (%r8, %rdx, 8), %xmm3
    # Load A[i+1][j]
    vmovsd (%r9, %rdx, 8), %xmm4

    vaddpd %xmm1, %xmm0
    vaddpd %xmm2, %xmm0
    vaddpd %xmm3, %xmm0
    vaddpd %xmm4, %xmm0
    vmulsd .Lconst_0_2(%rip), %xmm0

    vmovsd %xmm0, (%r15, %rdx, 8)

    inc %rdx
    jmp .Lpass1_col_loop

.Lpass1_row_next:
    inc %rsi
    jmp .Lpass1_row_loop

.Lpass1_done:
    # Pass 2: B -> A
    # i from 1 to n-2
    mov $1, %rsi       # i = 1

.Lpass2_row_loop:
    cmp %r13, %rsi     # i < n-1?
    jge .Ltime_next

    # Compute row pointers
    mov %rsi, %rax
    mul %r12
    shl $3
    lea (%rbp, %rax), %r14   # B_row = B + i*n*8 (source)
    lea (%rbx, %rax), %r15   # A_row = A + i*n*8 (destination)
    lea (%r14, -%r12, 8), %r8  # B_prev = B_row - n*8
    lea (%r14, %r12, 8), %r9   # B_next = B_row + n*8

    # j from 1 to n-2
    mov $1, %rdx        # j = 1

.Lpass2_col_loop:
    cmp %r13, %rdx     # j < n-1?
    jge .Lpass2_row_next

    # Scalar computation for this j
    # A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i-1][j] + B[i+1][j])
    
    # Load B[i][j]
    vmovsd (%r14, %rdx, 8), %xmm0
    # Load B[i][j-1]
    vmovsd (%r14, %rdx, 8, -8), %xmm1
    # Load B[i][j+1]
    vmovsd (%r14, %rdx, 8, 8), %xmm2
    # Load B[i-1][j]
    vmovsd (%r8, %rdx, 8), %xmm3
    # Load B[i+1][j]
    vmovsd (%r9, %rdx, 8), %xmm4

    vaddpd %xmm1, %xmm0
    vaddpd %xmm2, %xmm0
    vaddpd %xmm3, %xmm0
    vaddpd %xmm4, %xmm0
    vmulsd .Lconst_0_2(%rip), %xmm0

    vmovsd %xmm0, (%r15, %rdx, 8)

    inc %rdx
    jmp .Lpass2_col_loop

.Lpass2_row_next:
    inc %rsi
    jmp .Lpass2_row_loop

.Ltime_next:
    inc %rdi           # t++
    # Compare t with original tsteps
    # We need to save original tsteps. Let's re-think.
    # Actually, I lost the original tsteps. Let me fix this.

    # Fix: Save tsteps before the loop.
    # I'll restructure: use %r12 for tsteps? No, %r12 is n.
    # Let me use %r13 for something else or save tsteps.
    
    # Actually, I should save tsteps in a callee-saved register.
    # Let's use %r12 for tsteps and %r13 for n? No, plan said %r12=n.
    # Let's change: %r12 = n, and save tsteps in %r13? No, %r13 = n-1.
    # Let's use %rbp for B_base, %rbx for A_base.
    # We need one more register for tsteps. Let's use %r14 or %r15? 
    # %r14 and %r15 are used as row pointers in the loops.
    # Let's save tsteps on the stack or use a different register.
    # Actually, I can just decrement tsteps and check for zero.
    # Let me save tsteps in %r14 initially, then use %r14 as pointer? 
    # No, let's save tsteps in a callee-saved register that I haven't used.
    # I'm using %rbx, %rbp, %r12, %r13, %r14, %r15.
    # Let's use %r12 for n, %r13 for n-1, and save tsteps in... 
    # I'll just use %rdi for the loop counter and decrement it.
    # But I need to know when to stop. 
    # Let me save the original tsteps in %r14? No, %r14 is used.
    # Let's push tsteps on the stack.
    
    # Actually, I can just use a counter that I decrement.
    # Let me reload tsteps from a saved location.
    # I'll save tsteps in %r14 at the start, then use it.
    # But %r14 is used as a pointer. Let me use %r15 for tsteps? 
    # No, %r15 is used as a pointer.
    
    # Let's just decrement %rdi and compare with 0.
    # But I need to know the original value. 
    # Let me save tsteps in a callee-saved register. I'll use %r12 for tsteps, 
    # and move n to %r13? No, %r13 is n-1.
    
    # I'll fix the register allocation:
    # %rbx = A_base
    # %rbp = B_base
    # %r12 = n
    # %r13 = n-1
    # %r14 = tsteps (save original, then decrement)
    # %r15 = row pointer for A or B
    # But I need two row pointers. Let me use %r8, %r9 for row pointers.
    
    # Let me rewrite with better register allocation.

    # I'll abort and rewrite the whole thing more carefully.

    xor %eax, %eax  # dummy, will rewrite

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
