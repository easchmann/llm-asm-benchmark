.text
.globl bicg
.type bicg, @function

bicg:
    # Prologue - save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    movq    %rsp, %rbp
    subq    $8, %rsp          # Align stack to 16 bytes

    # Arguments:
    # %rdi = m, %rsi = n, %rdx = A, %rcx = s, %r8 = q, %r9 = p
    # 7th arg (r) is at 16(%rsp) before our sub $8, so now at 16(%rsp) + 8 = 24(%rbp)?
    # Actually: after pushq x8, rsp decreased by 64. Then mov rsp,rbp. Then sub 8.
    # The 7th arg was at the original rsp+8 (after 6 args in registers).
    # At function entry: rdi=arg1, rsi=arg2, rdx=arg3, rcx=arg4, r8=arg5, r9=arg6, stack[+8]=arg7
    # After 8 pushes (8*8=64 bytes), original rsp is at rbp+64.
    # The 7th arg is at original rsp+8 = rbp+64+8 = rbp+72? 
    # No: at entry, rsp points to original stack. arg7 is at 8(%rsp) at entry.
    # After 8 pushes, new rsp = old rsp - 64. So arg7 is at 8+64 = 72(%rsp) after pushes? 
    # Actually: at entry, memory at 8(%rsp) holds arg7 (since first 6 are in regs).
    # After pushing 8 registers, rsp decreased by 64. So the old 8(%rsp) is now at 8+64=72(%rsp) relative to new rsp? 
    # No: new_rsp = old_rsp - 64. So old_rsp = new_rsp + 64 = rbp + 64 (since rbp = new_rsp before sub 8, but we did mov rsp,rbp AFTER pushes).
    # Let me trace: 
    # Entry: rsp = R. arg7 at R+8.
    # push x8: rsp = R-64.
    # mov rsp,rbp: rbp = R-64.
    # sub 8: rsp = R-72.
    # So arg7 is at R+8 = (R-72) + 80 = 80(%rsp) = 8(%rbp).
    # Since rbp = R-64, R+8 = rbp + 72. And rsp = rbp - 8, so R+8 = rsp + 80.
    # Easier: arg7 is at 8(%rbp) + 64 = no. Let's just use the fact that at entry arg7 is at 8(%rsp_entry).
    # After our prologue, rsp_entry = rbp + 64 (since we pushed 8 regs). Wait no, rbp = rsp after 8 pushes = rsp_entry - 64.
    # So rsp_entry = rbp + 64. arg7 = rsp_entry + 8 = rbp + 72.
    
    movq    %rdi, %r14          # m
    movq    %rsi, %r13          # n
    movq    %rdx, %r15          # A base
    movq    %rcx, %rbx          # s base
    movq    %r8,  %r11          # q base
    movq    %r9,  %r10          # p base
    movq    72(%rbp), %r12      # r base (arg7)

    # Zero out s[0..m-1]
    movq    %r14, %rcx          # count = m
    movq    %rbx, %rax          # ptr = s
    xorpd   %xmm0, %xmm0        # zero
    # Vectorized zeroing (2 doubles at a time)
    shrq    $1, %rcx            # count / 2
zero_s_loop:
    jz      zero_s_end
    vmovupd %xmm0, (%rax)
    addq    $16, %rax
    decq    %rcx
    jmp     zero_s_loop
zero_s_end:
    # If m is odd, zero the last element
    movq    %r14, %rcx
    andq    $1, %rcx
    jz      zero_s_done
    # rax now points past the last zeroed vector, but we need s[m-1]
    # Actually, if m is odd, we zeroed (m-1) elements in vectors of 2, so (m-1)/2 vectors.
    # rax = s + (m-1) * 8 if m is odd? Let's recompute.
    # If m=3: we do 1 vector (2 elems), rax = s+16. Last elem is at s+16? No, s+16 is s[2].
    # If m=3, (m-1)/2 = 1 vector, rax = s + 1*16 = s+16. s[2] is at s+16. Yes.
    vmovsd  %xmm0, (%rax)
zero_s_done:

    # Main outer loop
    xorq    %r12, %r12          # i = 0 (reuse r12 as counter? No, r12 is r pointer)
    # Use %rax as i counter
    xorq    %rax, %rax          # i = 0

outer_loop:
    cmpq    %r13, %rax
    jge     outer_loop_done

    # A_row = A + i*m
    movq    %rax, %rcx
    imulq   %r14, %rcx
    leaq    (%r15, %rcx, 8), %rdx   # rdx = A_row pointer

    # Load r[i]
    vmovsd  (%r12, %rax, 8), %xmm0

    # Inner loop over j
    xorq    %rcx, %rcx          # j = 0

inner_loop:
    cmpq    %r14, %rcx
    jge     inner_loop_done

    # A[i*m + j] = *(rdx + j*8)
    # p[j] = *(r10 + j*8)
    vmovsd  (%rdx, %rcx, 8), %xmm1    # A_val
    vmovsd  (%r10, %rcx, 8), %xmm2    # p_val

    # q_acc += A_val * p_val
    vmulpd  %xmm2, %xmm1, %xmm3
    vaddpd  %xmm3, %xmm6, %xmm6       # xmm6 accumulates q[i]

    # s[j] += r[i] * A_val
    vmulpd  %xmm0, %xmm1, %xmm4
    vmovsd  (%rbx, %rcx, 8), %xmm5
    vaddpd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%rbx, %rcx, 8)

    incq    %rcx
    jmp     inner_loop

inner_loop_done:
    # Store q[i] = q_acc (xmm6)
    vmovsd  %xmm6, (%r11, %rax, 8)

    # Reset q accumulator for next iteration
    xorpd   %xmm6, %xmm6

    incq    %rax
    jmp     outer_loop

outer_loop_done:
    # Epilogue
    leaq    8(%rbp), %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size bicg, .-bicg
