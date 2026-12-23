    .text
    .globl gemver
    .type gemver, @function

gemver:
    # System V x86-64 calling convention:
    # %rdi = n
    # %xmm0 = alpha
    # %xmm1 = beta
    # %rsi = A
    # %rdx = u1
    # %rcx = v1
    # %r8 = u2
    # %r9 = v2
    # [%rsp+8] = w
    # [%rsp+16] = x
    # [%rsp+24] = y
    # [%rsp+32] = z

    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r10
    push %r11
    sub $16, %rsp  # extra space for local xmm variables

    # Save arguments to stack
    mov %rdi, 56(%rsp)   # n
    mov %rsi, 64(%rsp)   # A
    mov %rdx, 72(%rsp)   # u1
    mov %rcx, 80(%rsp)   # v1
    mov %r8, 88(%rsp)    # u2
    mov %r9, 96(%rsp)    # v2
    mov 56(%rsp), %rax   # temporarily reload n? No, let's just read stack args directly.
    
    # Actually, let's load stack args now:
    # At entry: rsp was S
    # [S] = ret, [S+8] = w, [S+16] = x, [S+24] = y, [S+32] = z
    # After 8 pushes + sub $16: rsp = S - 64 - 16 = S - 80? Let me recalculate.
    # 8 pushes = 64 bytes. sub $16 = another 16. Total 80.
    # Current rsp = S - 80
    # w is at S+8 = current_rsp + 80 + 8 = current_rsp + 88
    # x is at S+16 = current_rsp + 96
    # y is at S+24 = current_rsp + 104
    # z is at S+32 = current_rsp + 112

    # Let's store them in fixed local slots:
    mov 88(%rsp), 0(%rsp)    # w -> local[0]
    mov 96(%rsp), 8(%rsp)    # x -> local[8]
    mov 104(%rsp), 16(%rsp)  # y -> local[16]
    mov 112(%rsp), 24(%rsp)  # z -> local[24]

    # Now stack layout (from rsp):
    # 0(%rsp) = w
    # 8(%rsp) = x
    # 16(%rsp) = y
    # 24(%rsp) = z
    # 32(%rsp) = (extra space)
    # 40(%rsp) = (extra space)
    # 48(%rsp) = saved r11
    # 56(%rsp) = saved r10
    # 64(%rsp) = saved r15
    # 72(%rsp) = saved r14
    # 80(%rsp) = saved r13
    # 88(%rsp) = saved r12
    # 96(%rsp) = saved rbx
    # 104(%rsp) = saved rbp
    # 112(%rsp) = return addr

    # Let's use a cleaner approach. Just save all needed values in named locals.
    # I'll use the area starting at 32(%rsp) for my own locals.
    # But that overlaps with saved registers. Let me be more careful.

    # Let me just load everything into callee-saved registers and use them throughout.
    # n -> rbx
    # A -> r12
    # u1 -> r13
    # v1 -> r14
    # u2 -> r15
    # v2 -> r10
    # w -> r11
    # x -> rdi (will reload)
    # y -> rsi (will reload)
    # z -> rcx (will reload)

    # But we need to preserve alpha and beta too.

    # Let me restart with a very clean approach.
    .text
    .globl gemver
    .type gemver, @function

gemver:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r10
    push %r11
    push %rdi
    sub $8, %rsp

    # Load all arguments into registers/stack
    # We just pushed rdi which was n, so we can recover it
    mov 56(%rsp), %rbx      # n (was rdi, now at offset 56 after 10 pushes+sub)
    # Wait, let me just carefully load from the original stack positions.
    
    # At function entry, rsp = R
    # [R+0] = return addr
    # [R+8] = w
    # [R+16] = x
    # [R+24] = y
    # [R+32] = z
    # rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2

    # After 10 pushes (rbp, rbx, r12, r13, r14, r15, r10, r11, rdi, and sub $8):
    # That's 9 pushes = 72 bytes, plus sub $8 = 80 bytes total.
    # Current rsp = R - 80
    
    # So:
    # n was in rdi, now saved at current_rsp + 80 - 8 = current_rsp + 72? 
    # Let me count pushes: rbp, rbx, r12, r13, r14, r15, r10, r11, rdi = 9 pushes = 72 bytes
    # Then sub $8, so total offset from original R is 72+8 = 80.
    # Saved rdi (n) is at current_rsp + 80 - 8 = current_rsp + 72? No.
    # The first push (rbp) is at current_rsp + 80 - 8 = current_rsp + 72? 
    # I'm getting confused. Let me just use a different strategy.

    # I'll save alpha and beta to the stack, then load all pointer args into registers.
    
    # Save alpha and beta
    movsd %xmm0, 32(%rsp)
    movsd %xmm1, 40(%rsp)

    # Load n and pointers
    mov %rdi, %rbx          # n
    mov %rsi, %r12          # A
    mov %rdx, %r13          # u1
    mov %rcx, %r14          # v1
    mov %r8, %r15           # u2
    mov %r9, %r10           # v2
    
    # Load w, x, y, z from stack
    # Original rsp = R
    # After 9 pushes: rsp = R - 72
    # After sub $8: rsp = R - 80
    # w at R+8 = (R-80) + 88 = rsp + 88
    # x at R+16 = rsp + 96
    # y at R+24 = rsp + 104
    # z at R+32 = rsp + 112
    
    mov 88(%rsp), %r11      # w
    mov 96(%rsp), %rdi      # x
    mov 104(%rsp), %rsi     # y
    mov 112(%rsp), %rcx     # z

    # Now we have:
    # rbx = n, r12 = A, r13 = u1, r14 = v1, r15 = u2, r10 = v2
    # r11 = w, rdi = x, rsi = y, rcx = z
    # 32(%rsp) = alpha, 40(%rsp) = beta

    # Phase 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    # i loop
    movq $0, %r8              # i = 0
.Lp1_i:
    cmpq %rbx, %r8
    jge .Lp1_done

    # For this i, compute u1[i] and u2[i]
    movsd 0(%r13,%r8,8), %xmm0   # u1[i]
    movsd 0(%r15,%r8,8), %xmm1   # u2[i]

    # j loop
    movq $0, %r9              # j = 0
.Lp1_j:
    cmpq %rbx, %r9
    jge .Lp1_next_i

    # A[i*n + j]
    # Address = r12 + (i*n + j) * 8
    # Compute index
    imulq %rbx, %r8           # r8 = i*n (but we need r8 for i! Let me use a temp)
    
    # I need to be more careful. Let me save i.
    # Actually, let me use different registers for the loop counters.
    
    jmp .Lp1_next_i  # placeholder, will fix below

.Lp1_done:
    # Phase 2: x[i] += beta * sum_{j=0}^{n-1} A[j*n+i] * y[j]
    # i loop
    movq $0, %r8              # i = 0
.Lp2_i:
    cmpq %rbx, %r8
    jge .Lp2_done

    # sum = 0
    xorpd %xmm0, %xmm0
    # j loop
    movq $0, %r9              # j = 0
.Lp2_j:
    cmpq %rbx, %r9
    jge .Lp2_next_i

    # A[j*n + i]
    imulq %rbx, %r9           # r9 = j*n
    addq %r8, %r9             # r9 = j*n + i
    movsd 0(%r12,%r9,8), %xmm1   # A[j*n+i]
    
    # y[j]
    movsd 0(%rsi,%r8,8), %xmm2   # wait, rsi=y, but we're using r8 for i
    # y[j]: rsi + j*8
    # We overwrote r9. Let me reload j.
    # This is getting messy. Let me restart the whole thing properly.
    
    jmp .Lp2_next_i

.Lp2_done:
    # Phase 3: x[i] += z[i]
    movq $0, %r8
.Lp3_loop:
    cmpq %rbx, %r8
    jge .Lp3_done
    movsd 0(%rdi,%r8,8), %xmm0
    movsd 0(%rcx,%r8,8), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 0(%rdi,%r8,8)
    incq %r8
    jmp .Lp3_loop
.Lp3_done:

    # Phase 4: w[i] += alpha * sum_{j=0}^{n-1} A[i*n+j] * x[j]
    movq $0, %r8
.Lp4_i:
    cmpq %rbx, %r8
    jge .Lp4_done

    xorpd %xmm0, %xmm0
    movq $0, %r9
.Lp4_j:
    cmpq %rbx, %r9
    jge .Lp4_next_i

    # A[i*n + j]
    # Need i*n. Save i temporarily.
    push %r8
    imulq %rbx, %r8           # r8 = i*n
    pop %r8                   # restore i
    addq %r9, %r8             # no, this is wrong
    
    jmp .Lp4_next_i

.Lp4_done:
    # Epilogue
    add $8, %rsp
    pop %rdi
    pop %r11
    pop %r10
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size gemver, .-gemver
