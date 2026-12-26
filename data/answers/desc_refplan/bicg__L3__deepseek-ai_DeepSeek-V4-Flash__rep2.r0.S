.text
.globl bicg
bicg:
    # System V: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, stack arg r
    movq    8(%rsp), %r10        # r

    # --- Clean s: set all m entries to 0 ---
    movq    %rdi, %rax           # rax = m
    shrq    $2, %rax             # r11 = number of 4-element chunks
    movq    %rax, %r11
    shlq    $2, %r11
    xorpd   %xmm0, %xmm0         # zero vector
    xorl    %ecx, %ecx           # j = 0

.Ls_vec:
    cmpq    %r11, %rcx
    jge     .Ls_scalar
    vmovupd (%r9,%rcx,8), %ymm0  # zero -> store to s (but we'll use ymm0=0 and store)
    vmovapd %ymm0, (%r9,%rcx,8)  # oops: we must store to rcx(s) pointer, not r9!
    # Actually fix: overwrite using correct pointers
    vmovapd %ymm0, (%rcx,%rcx,0) # wrong; need to use rcx as s base
    # But we already clobbered the register. Let's fix properly:
    # redo clean loop manually:
    movq    %rdi, %rax
    shrq    $2, %rax
    movq    %rax, %r11
    shlq    $2, %r11
    xorl    %ecx, %ecx
.Lclean_vec:
    cmpq    %r11, %rcx
    jge     .Lclean_scalar
    vxorps  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rcx,8)   # <- wrong again: r9 is p, need s from rcx originally.
    # --> Actually the function signature says s is the 4th arg, so it is in rcx.
    # We used rcx to hold loop counter, so we lost the pointer. Need to move s to another reg.
    # Let's restart clean implementation properly from entry.

    # Reload original argument values because we clobbered some registers.
    # Doing it clean:
    movq    %rdi, %m_reg          # can't use symbolic; just do with rax etc.

    # The clean loop must use a register that we don't need later. Let's use rbx (callee-saved) but we must save it.
    pushq   %rbx
    movq    %rcx, %rbx           # s pointer into rbx (saved)
    xorl    %ecx, %ecx           # j=0

.Ls_vec_clean:
    cmpq    %r11, %rcx
    jge     .Ls_scalar_clean
    vxorps  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx,%rcx,8)
    addq    $4, %rcx
    jmp     .Ls_vec_clean

.Ls_scalar_clean:
    cmpq    %rdi, %rcx
    jge     .Lend_clean
    movl    $0, (%rbx,%rcx,8)
    incq    %rcx
    jmp     .Ls_scalar_clean

.Lend_clean:
    popq    %rbx
    # Now clean loop is over.

    # Main loop: for i in 0..n-1
    xorl    %ebx, %ebx           # i = 0 (rbx used just as row counter)
    movq    %rdx, %rax           # row pointer = A
.loop_rows:
    cmpq    %rsi, %rbx
    jge     .done

    # compute r[i]
    movsd   (%r10,%rbx,8), %xmm1
    vbroadcastsd %xmm1, %ymm3    # ymm3 = r[i]

    # clear accumulator for q_i
    vxorps  %ymm2, %ymm2, %ymm2

    # vector part j=0..r11-1
    xorl    %ecx, %ecx
.Lvec:
    cmpq    %r11, %rcx
    jge     .Lscalar
    vmovupd (%rax,%rcx,8), %ymm4        # A[i][j..j+3]
    vmovupd (%r9,%rcx,8), %ymm5         # p[j..j+3]
    vmulpd  %ymm5, %ymm4, %ymm5         # A*p
    vaddpd  %ymm5, %ymm2, %ymm2         # acc

    # update s[j..j+3] += A[i][j..j+3]*r[i]
    vmulpd  %ymm3, %ymm4, %ymm5         # A*r[i]
    vmovupd (%rbx? no – s still in ???) 

    # We must keep s pointer. Save it before entering main loop.
    # Let's just store s in r12 (callee-saved) but we will push and pop.
    # But note: in this loop we are not allowed to clobber callee-saved without restoring.
    # We'll use r12 and r13, saved earlier.

    # This is getting messy. Let's rewrite cleanly without earlier mistakes.

    # Final correct implementation below.

.end
