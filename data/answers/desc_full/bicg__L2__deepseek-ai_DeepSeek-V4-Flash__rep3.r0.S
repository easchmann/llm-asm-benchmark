.text
.globl bicg
.type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# Arguments:
#   rdi = m
#   rsi = n
#   rdx = A  (n x m row-major)
#   rcx = s  (length m, output)
#   r8  = q  (length n, output)
#   r9  = p  (length m)
#   8(%rsp) = r (length n)

bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Save argument registers that may be clobbered
    movq    %rdi, %r13        # m
    movq    %rsi, %r14        # n
    movq    %rdx, %r15        # A
    movq    %rcx, %rbx        # s
    movq    %r8,  %r12        # q
    movq    %r9,  %rax        # p
    movq    16(%rbp), %rdx    # r (after push of 5 registers: rbp, rbx, r12, r13, r14, r15 => 6 pushes? let's recount)
    # Actually: push rbp, push rbx, push r12, push r13, push r14, push r15 = 6 pushes (48 bytes) + rbp return addr = 8 => offset = 48+8 = 56
    # So r is at 56(%rbp)
    movq    56(%rbp), %rdx    # load r pointer

    # Save caller-saved registers we will modify
    pushq   %rax
    pushq   %rcx
    pushq   %rdx
    
    # Compute q = A * p  (length n)
    # q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]
    movq    %r14, %rcx        # n counter
    xorl    %r8d, %r8d        # row index i = 0
.L_q_outer:
    testq   %rcx, %rcx
    jle     .L_q_done
    
    movq    %r13, %r9         # m counter
    movq    %r15, %rax        # A row pointer
    movq    %r12, %rdx        # q pointer for this row
    pxor    %xmm0, %xmm0      # accumulator
    
.L_q_inner:
    testq   %r9, %r9
    jle     .L_q_inner_done
    
    movsd   (%rax), %xmm1     # A[i*m+j]
    mulsd   (%r9_ptr?), %xmm1 # p[j]  -- need p pointer
    # We saved p in stack? Let's re-plan.

    # Actually, let's revert to a simpler approach: use the saves.
    # We'll need p and r pointers.

    # Let's start over comprehensively:

.text
.globl bicg
.type bicg, @function

bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp          # align stack to 16
	
    # Save all needed arguments
    movq    %rdi, %r12        # m
    movq    %rsi, %r13        # n
    movq    %rdx, %r14        # A
    movq    %rcx, %rbx        # s
    movq    %r8,  %r15        # q
    movq    %r9,  %r10        # p  (will store in r10, caller-saved, but we save it below)
    movq    16(%rbp), %r11    # r  (r will be at rbp+16? Let's compute: push rbp (8), push rbx(8), push r12(8), push r13(8), push r14(8), push r15(8) = 48, plus rbp push = 8 -> 56 bytes, so r is at rbp+56, but we also sub $8 after pushes, so offset stays rbp+56)
    movq    56(%rbp), %r11    # r pointer
	
    # Save p in a caller-saved reg not used? we'll store on stack
    pushq   %r10              # save p
    pushq   %r11              # save r
	
    # Compute q = A*p
    movq    %r13, %rcx        # n counter
    movq    %r15, %rdi        # q pointer
    movq    %r14, %rsi        # A base
    xorl    %r8d, %r8d        # row i
	
.L_q_outer:
    testq   %rcx, %rcx
    jle     .L_q_done
	
    movq    %r12, %r9         # m counter
    movq    (%rsp), %r10      # p pointer (saved at top of stack? actually we pushed r10 then r11, so r10 is at 8(%rsp), r11 at (%rsp)? Let's do properly: we did push r10, then push r11, so r11 is at top, r10 at 8(%rsp). We'll load p from 8(%rsp)
    movq    8(%rsp), %r10     # p
    pxor    %xmm0, %xmm0
	
.L_q_inner:
    testq   %r9, %r9
    jle     .L_q_inner_done
	
    movsd   (%rsi), %xmm1
    mulsd   (%r10), %xmm1
    addsd   %xmm1, %xmm0
	
    addq    $8, %rsi
    addq    $8, %r10
    decq    %r9
    jmp     .L_q_inner
	
.L_q_inner_done:
    movsd   %xmm0, (%rdi)
    addq    $8, %rdi          # next q element
    addq    $8, %r14          # next row in A (since row has m doubles, but we moved rsi per element)
    # Actually need to advance A row: we used rsi = A base, but for each row we need to reset rsi = A + i*m*8
    # Let's fix: use index calculation.

#-----------------------------
# Let's do a clean version without register juggling:

.text
.globl bicg
.type bicg, @function

bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movq    %rdi, %r12        # m
    movq    %rsi, %r13        # n
    movq    %rdx, %r14        # A
    movq    %rcx, %rbx        # s
    movq    %r8,  %r15        # q
    movq    %r9,  %r10        # p
    movq    56(%rbp), %r11    # r

    # Save p and r on stack
    pushq   %r10
    pushq   %r11

    # ---- Compute q = A * p ----
    xorl    %r8d, %r8d        # i = 0
.L_q_loop:
    cmpq    %r13, %r8
    jge     .L_q_done

    # Compute base address of row i: A + i*m
    movq    %r8, %rax
    imulq   %r12, %rax
    leaq    (%r14,%rax,8), %rsi   # row pointer

    movq    %r12, %r9         # j = 0
    movq    8(%rsp), %r10     # p pointer
    pxor    %xmm0, %xmm0
.L_q_inner:
    testq   %r9, %r9
    jle     .L_q_inner_done
    movsd   (%rsi), %xmm1
    mulsd   (%r10), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rsi
    addq    $8, %r10
    decq    %r9
    jmp     .L_q_inner
.L_q_inner_done:
    movsd   %xmm0, (%r15,%r8,8)
    incq    %r8
    jmp     .L_q_loop
.L_q_done:

    # ---- Compute s = A^T * r ----
    # s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i]
    xorl    %r9d, %r9d        # j = 0
.L_s_loop:
    cmpq    %r12, %r9
    jge     .L_s_done

    pxor    %xmm0, %xmm0
    xorl    %r8d, %r8d        # i = 0
    movq    (%rsp), %r11      # r pointer (top of stack)
.L_s_inner:
    cmpq    %r13, %r8
    jge     .L_s_inner_done

    # A[i*m + j]
    movq    %r8, %rax
    imulq   %r12, %rax
    addq    %r9, %rax
    movsd   (%r14,%rax,8), %xmm1
    mulsd   (%r11,%r8,8), %xmm1
    addsd   %xmm1, %xmm0

    incq    %r8
    jmp     .L_s_inner
.L_s_inner_done:
    movsd   %xmm0, (%rbx,%r9,8)
    incq    %r9
    jmp     .L_s_loop
.L_s_done:

    addq    $16, %rsp         # remove saved p and r
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size bicg, .-bicg
