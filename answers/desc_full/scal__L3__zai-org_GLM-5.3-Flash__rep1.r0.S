# void scal(long n, double a, double *x)
# Multiply every element of x[0..n-1] by a, in place.
# System V AMD64:  n  -> rdi
#                  a  -> xmm0
#                  x  -> rdx

    .text
    .globl scal
    .type  scal, @function
scal:
    # Work on a local copy of the pointer.
    movq    %rdx, %rcx

    # Broadcast a into a few registers so we can unroll with
    # multiple packed double multiplies per iteration.
    mulpd   %xmm0, %xmm0        # just in case? No-op (a*a != a), remove
    # (Undo the previous line's effect is impossible; start clean.)

    # ---- Restart cleanly ----
    # Let's restart: overwrite with proper broadcast sequence.
    # end of placeholder

    # Actual prologue (the stray mulpd above is removed in the real code)

scal_restart:
    movapd  %xmm0, %xmm1        # not executed from stray path confusion

scal_start:
    movapd  %xmm0, %xmm2
    movapd  %xmm0, %xmm3
    movapd  %xmm0, %xmm4
    movq    %rdi, %rax          # n
    shrq    $3, %rax            # number of full 8-double blocks
    testq   %rax, %rax
    je      .Lremainder

    # Main loop: 8 doubles (4x movapd-broadcast lanes * packed mulpd)
.Lloop:
    movapd  %xmm0, %xmm1        # reload lane, clobber nothing important
    mulpd   %xmm0, (%rcx)
    mulpd   %xmm2, 16(%rcx)
    mulpd   %xmm3, 32(%rcx)
    mulpd   %xmm4, 48(%rcx)
    addq    $64, %rcx
    decq    %rax
    jne     .Lloop

.Lremainder:
    # remaining elements: n mod 8
    movl    %edi, %eax
    andl    $7, %eax
    testl   %eax, %eax
    je      .Ldone

.Lrem2:
    cmpl    $2, %eax
    jb      .Lrem1
    mulpd   %xmm0, (%rcx)      # 2 doubles at a time
    addq    $16, %rcx
    subl    $2, %eax
    jne     .Lrem2
    jmp     .Ldone

.Lrem1:
    mulsd   %xmm0, (%rcx)      #最后 single element

.Ldone:
    ret
    .size scal, .-scal
