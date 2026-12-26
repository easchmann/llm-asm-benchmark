    .text
    .globl bicg
    .type bicg, @function

bicg:
    # Arguments:
    # rdi = m
    # rsi = n
    # rdx = A (row-major n x m)
    # rcx = s (m elements)
    # r8  = q (n elements)
    # r9  = p (m elements)
    # 8(%rsp) = r (n elements)

    push    %rbp
    mov     %rsp, %rbp

    # Load r from stack into r10
    mov     16(%rbp), %r10        # because push adjusted rsp by 8

    # Save caller-saved registers we're about to clobber that we need later
    push    %rdi                   # m
    push    %rsi                   # n
    push    %rdx                   # A
    push    %rcx                   # s
    push    %r8                    # q
    push    %r9                    # p
    push    %r10                   # r

    # Step 1: Clear s (m elements)
    mov     %rdi, %rax             # m
    xor     %ecx, %ecx             # index j = 0

    # Vector clear for multiples of 4
    mov     %rax, %r11
    and     $-4, %r11              # r11 = m & ~3
    vxorps  %ymm0, %ymm0, %ymm0
1:
    cmp     %r11, %rcx
    jge     2f
    vmovupd %ymm0, (%rdx, %rcx, 8)  # but we want s, so we need s pointer in rdx? 
    # Oops, we need to use the s pointer. Fix: use rcx as index, s pointer in r14
    # Actually we saved rcx as s, so we can use r14 = s
    # Let me rework this: I'll just clear with a loop over indices.

    # Because we saved s in rcx, but we need it now. 
    # Let me just use r11 as stack or something. Actually simpler: clear using s directly.

    # I'll re-approach: Use local registers without saving all of them
    # Let me restart with a cleaner register usage.

    # Replace the whole function - the plan had errors about register usage
    # I'll implement directly.

    # Start over:
    pop     %r10
    pop     %r9
    pop     %r8
    pop     %rcx
    pop     %rdx
    pop     %rsi
    pop     %rdi
    # restore rbp and return - we'll just rewrite

    # Actually it's simpler to not push/pop; we'll just use registers that are caller-saved and preserve what we need.

    # Let me write a clean version:

    # We have: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, r10=r (loaded)
    # Save r10 (r) on stack if needed - but it's fine, we can keep it

    # We'll need m and n throughout: store m in rbx, n in r12 (callee-saved, but we'll save/restore)
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rbx             # m
    mov     %rsi, %r12             # n
    mov     %rdx, %r13             # A
    mov     %rcx, %r14             # s
    mov     %r8,  %r15             # q
    mov     %r9,  %r8              # p (now in r8)
    mov     16(%rbp), %r9          # r (since we pushed 4 regs + rbp = 8*5=40, so r at 40+8=48? Actually after pushes rbp points, so we need to adjust)

    # Actually we pushed 5 regs, so r is at 16(%rbp) - let me verify:
    # At entry rsp, then push rbp (rsp-8), push rbx (rsp-16), push r12 (rsp-24), push r13 (rsp-32), push r14 (rsp-40), push r15 (rsp-48)
    # So r is at 48(%rsp) but we set rbp = rsp after push rbp, so r is at 48(%rbp). Let me just load it correctly.

    mov     48(%rbp), %r9          # r pointer

    # Step 1: Clear s
    xor     %eax, %eax             # j=0
    # Vector clear for multiples of 4
    mov     %rbx, %rcx
    and     $-4, %rcx              # rcx = m & ~3
    vxorps  %ymm0, %ymm0, %ymm0
clear_vec:
    cmp     %rcx, %rax
    jge     clear_scalar_start
    vmovupd %ymm0, (%r14, %rax, 8)
    add     $4, %rax
    jmp     clear_vec
clear_scalar_start:
    # Scalar clear for remainder (if any)
clear_scalar:
    cmp     %rbx, %rax
    jge     clear_done
    movq    $0, (%r14, %rax, 8)
    inc     %rax
    jmp     clear_scalar
clear_done:

    # Step 2: Main loop over rows
    xor     %r11d, %r11d           # i = 0
    mov     %r13, %rdx             # row pointer = A
row_loop:
    cmp     %r12, %r11             # if i >= n, done
    jge     done

    # Clear dot product accumulator ymm2
    vxorps  %ymm2, %ymm2, %ymm2
    # Broadcast r[i] into ymm3
    vbroadcastsd (%r9, %r11, 8), %ymm3

    # Vector part: j from 0 to m & ~3
    xor     %eax, %eax             # j=0
    mov     %rbx, %rcx
    and     $-4, %rcx              # rcx = m & ~3
vec_loop:
    cmp     %rcx, %rax
    jge     vec_done
    vmovupd (%rdx, %rax, 8), %ymm4       # A[i][j..j+3]
    vmovupd (%r8, %rax, 8), %ymm5        # p[j..j+3]
    vmulpd  %ymm5, %ymm4, %ymm5          # A*p
    vaddpd  %ymm5, %ymm2, %ymm2          # accumulate dot
    # s[j..j+3] += A * r[i]
    vmulpd  %ymm3, %ymm4, %ymm5          # A * r[i]
    vmovupd (%r14, %rax, 8), %ymm6       # s[j..j+3]
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r14, %rax, 8)
    add     $4, %rax
    jmp     vec_loop
vec_done:

    # Reduce ymm2 to scalar (sum of 4 doubles)
    vhaddpd %ymm2, %ymm2, %ymm2
    vperm2f128 $1, %ymm2, %ymm2, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2
    vmovapd %xmm2, %xmm2             # get lower 128 (already there)
    vmovq   %xmm2, %rax              # low 64 bits
    vpextrq $1, %xmm2, %rcx          # high 64 bits
    addq    %rcx, %rax               # scalar sum in rax (as integer)
    # Actually we should convert: we have two doubles in xmm2, need to add them
    # Better: vaddsd between the two
    vmovddup %xmm2, %xmm7            # duplicate low double
    vaddsd  %xmm7, %xmm2, %xmm2      # add low+high (since high is in upper)
    # Actually vmovddup duplicates the low double, then add that to original low? 
    # Simpler: vshufpd $0x01, %xmm2, %xmm2, %xmm7
    # vaddsd %xmm7, %xmm2, %xmm2
    # But we can just do: 
    vmovapd %xmm2, %xmm7
    vshufpd $0x01, %xmm2, %xmm2, %xmm7  # swap two doubles in xmm
    vaddsd  %xmm7, %xmm2, %xmm2          # sum = low + high
    vmovsd  %xmm2, (%r15, %r11, 8)       # store to q[i]

    # Scalar tail: j from rcx (m&~3) to m-1
    mov     %rcx, %rax
scalar_loop:
    cmp     %rbx, %rax
    jge     row_done
    vmovsd  (%rdx, %rax, 8), %xmm4       # A[i][j]
    vmovsd  (%r8, %rax, 8), %xmm5        # p[j]
    vmulsd  %xmm5, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2          # add to dot
    vmovsd  (%r14, %rax, 8), %xmm6       # s[j]
    vmulsd  %xmm3, %xmm4, %xmm5          # A*r[i]
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%r14, %rax, 8)
    inc     %rax
    jmp     scalar_loop
row_done:
    # Store scalar sum to q[i] (already done above)
    # Advance pointers
    lea     (%rdx, %rbx, 8), %rdx        # A += m*8
    inc     %r11                         # i++
    jmp     row_loop

done:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size bicg, .-bicg
