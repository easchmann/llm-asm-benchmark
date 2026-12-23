    .section .text
    .globl bicg
    .type bicg, @function

bicg:
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = s
    # r8  = q
    # r9  = p
    # 8(%rsp) = r

    movq    8(%rsp), %r10          # r10 = r

    # Precompute 8*m in r11 (caller-saved)
    movq    %rdi, %r11
    salq    $3, %r11               # r11 = 8*m

    # Compute m & -4 for vector loop bounds
    # We'll use rax for the column index j

    # Clear s to zero
    # Vector part: 4 doubles at a time
    movq    %rdi, %rax
    andq    $-4, %rax              # rax = m & -4 (max vector index)

    movq    $0, %rcx                # We need a separate counter, let's use rdx temporarily? No, rdx is A.
    # Actually, let's use a different approach. Let's just use rax as the counter and store the original A pointer.
    # Wait, I used rdx for A. I should save A pointer or use it directly.
    # Let's restart the clearing part more carefully.
    
    # Actually, the previous code used rdx as A and advanced it. That's fine.
    # But the clearing of s should happen before the main loop.
    
    # Let's clear s first.
    movq    %rcx, %r12             # Save s pointer in r12 (callee-saved, must restore)
    pushq   %r12                   # Save r12 on stack (or just be careful)
    # Actually, let's just use rax as the counter and not modify rdx, rcx, etc unnecessarily.
    
    # Let's use a scratch register for the loop counter. rax is caller-saved.
    movq    %rcx, %r12             # r12 = s (callee-saved, save it)
    pushq   %r12
    
    # Clear s vector part
    movq    %rdi, %rax
    andq    $-4, %rax              # rax = m & -4
    cmpq    $0, %rax
    jle     .Lclear_s_vec_done
    
    movq    $0, %rdx                # rdx will be the index * 8? No, let's use rdx as byte offset?
    # Let's use rdx as the index j (element index)
    movq    $0, %rdx
.Lclear_s_vec_loop:
    vpxor   %xmm0, %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r12,%rdx,8)
    addq    $4, %rdx
    cmpq    %rax, %rdx
    jl      .Lclear_s_vec_loop
.Lclear_s_vec_done:

    # Clear s scalar tail
    movq    %rdi, %rax              # rax = m
    cmpq    %rdx, %rax
    jge     .Lclear_s_all_done
.Lclear_s_scalar_loop:
    vpxor   %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r12,%rdx,8)
    addq    $1, %rdx
    cmpq    %rax, %rdx
    jl      .Lclear_s_scalar_loop
.Lclear_s_all_done:
    popq    %r12                    # Restore r12

    # Main loop over rows
    # rdx = A (current row start)
    # rsi = n (row count)
    # r10 = r (current r element pointer)
    # r8  = q (current q element pointer)
    # r9  = p

    cmpq    $0, %rsi
    jle     .Lall_done

.Louter_loop:
    # Load r[i] and broadcast
    vmovsd  (%r10), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # Clear ymm2 for dot product accumulation
    vpxor   %ymm2, %ymm2, %ymm2

    # Vector part: j from 0 to (m & -4) - 1, step 4
    movq    %rdi, %rax
    andq    $-4, %rax              # rax = m & -4
    cmpq    $0, %rax
    jle     .Lvec_done

    movq    $0, %rdx                # rdx = column index j
.Linner_vec:
    # Load A[i][j..j+3]
    vmovupd (%rdx, 4*0), %ymm4      # Wrong: A is in rdx? No, A pointer is in rdx originally, but we used rdx as index.
    # I need to keep the A pointer separate. Let's use r13 for A pointer (callee-saved, save/restore)
    # This is getting messy. Let me restart with proper register allocation.
    
    .Lrestart:
    # Actually, let's just write it cleanly.
    
    jmp     .Lrestart              # Placeholder to force myself to rewrite properly

# The above is getting confused. Let me write a clean version.

    .previous
    .section .text
    .globl bicg
    .type bicg, @function

bicg:
    # Prologue
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Arguments
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = s
    # r8  = q
    # r9  = p
    # 8(%rsp) = r (now at 16(%rsp) due to pushes)
    
    movq    16(%rsp), %r10          # r10 = r pointer
    
    # Set up pointers
    movq    %rdx, %r12              # r12 = A base
    movq    %rcx, %r13              # r13 = s pointer
    movq    %r8,  %r14              # r14 = q pointer
    movq    %r9,  %r15              # r15 = p pointer
    
    # Compute row stride: 8*m
    movq    %rdi, %rax
    salq    $3, %rax                # rax = 8*m
    
    # Clear s to zero
    movq    %rdi, %rcx              # rcx = m (temporarily)
    andq    $-4, %rcx               # rcx = m & -4
    
    movq    $0, %rdx                # rdx = column index j
    cmpq    $0, %rcx
    jle     .Lclear_s_vec_done
.Lclear_s_vec_loop:
    vpxor   %xmm0, %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rdx,8)
    addq    $4, %rdx
    cmpq    %rcx, %rdx
    jl      .Lclear_s_vec_loop
.Lclear_s_vec_done:

    # Scalar tail for clearing s
    movq    %rdi, %rcx              # rcx = m
    cmpq    %rdx, %rcx
    jge     .Lclear_s_all_done
.Lclear_s_scalar_loop:
    vpxor   %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rdx,8)
    addq    $1, %rdx
    cmpq    %rcx, %rdx
    jl      .Lclear_s_scalar_loop
.Lclear_s_all_done:

    # Main loop over rows
    movq    %rdi, %r11              # r11 = m
    movq    %rsi, %rcx              # rcx = n (row counter)
    cmpq    $0, %rcx
    jle     .Lall_done

    # r12 = A base
    # r13 = s
    # r14 = q
    # r15 = p
    # r10 = r
    # r11 = m

.Louter_loop:
    # Load r[i] and broadcast
    vmovsd  (%r10), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # Clear ymm2 for dot product accumulation
    vpxor   %ymm2, %ymm2, %ymm2

    # Compute m & -4 for vector bounds
    movq    %r11, %rdx
    andq    $-4, %rdx               # rdx = m & -4
    cmpq    $0, %rdx
    jle     .Lvec_done

    movq    $0, %rax                # rax = column index j
.Linner_vec:
    # Load A[i][j..j+3] from r12
    vmovupd (%r12,%rax,8), %ymm4
    # Load p[j..j+3]
    vmovupd (%r15,%rax,8), %ymm5
    # ymm2 += A * p
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    # s[j..j+3] += A[i][j..j+3] * r[i]
    # Reload A into ymm6
    vmovupd (%r12,%rax,8), %ymm6
    vmulpd  %ymm3, %ymm6, %ymm6
    # Load current s
    vmovupd (%r13,%rax,8), %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%r13,%rax,8)

    addq    $4, %rax
    cmpq    %rdx, %rax
    jl      .Linner_vec
.Lvec_done:

    # Scalar tail: j from (m & -4) to m-1
    movq    %r11, %rdx
    andq    $-4, %rdx               # rdx = m & -4
    cmpq    %r11, %rdx
    jge     .Lscalar_done

.Linner_scalar:
    # Load A[i][j]
    vmovsd  (%r12,%rdx,8), %xmm4
    # Load p[j]
    vmovsd  (%r15,%rdx,8), %xmm5
    # sum += A * p
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    # s[j] += A[i][j] * r[i]
    # Reload A into xmm6
    vmovsd  (%r12,%rdx,8), %xmm6
    vmulsd  %xmm3, %xmm6, %xmm6
    # Load current s[j]
    vmovsd  (%r13,%rdx,8), %xmm7
    vaddsd  %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, (%r13,%rdx,8)

    addq    $1, %rdx
    cmpq    %r11, %rdx
    jl      .Linner_scalar
.Lscalar_done:

    # Reduce ymm2 to scalar sum
    # ymm2 = [a, b, c, d]
    vpermilpd $0x11, %ymm2, %ymm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vmovsd  %xmm2, (%r14)

    # Advance pointers
    addq    %rax, %r12              # r12 += 8*m
    addq    $8, %r10                # r10 += 8 (next r element)
    addq    $8, %r14                # r14 += 8 (next q element)
    decq    %rcx
    jnz     .Louter_loop

.Lall_done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret
    .size bicg, .-bicg
