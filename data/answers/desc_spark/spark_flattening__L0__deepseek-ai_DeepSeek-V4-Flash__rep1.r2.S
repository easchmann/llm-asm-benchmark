    .text
    .globl spark_flattening

    .section .rodata
    .align 8
.Lconst_1:     .double 1.0
.Lconst_0_85:  .double 0.85
.Lconst_0_75:  .double 0.75
.Lconst_0_25:  .double 0.25
.Lconst_0_50:  .double 0.50
.Lconst_1e_99: .double 1e-99
.Lconst_0_10:  .double 0.10
    .align 16
.Labs_mask:    .quad 0x7FFFFFFFFFFFFFFF
               .quad 0x7FFFFFFFFFFFFFFF
    .text

spark_flattening:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Load constants
    movsd   .Lconst_1(%rip), %xmm14      # 1.0
    movsd   .Lconst_0_85(%rip), %xmm13   # 0.85
    movsd   .Lconst_0_75(%rip), %xmm12   # 0.75
    movsd   .Lconst_0_50(%rip), %xmm11   # 0.50
    movsd   .Lconst_1e_99(%rip), %xmm10  # 1e-99
    movsd   .Lconst_0_10(%rip), %xmm9    # 0.10
    xorpd   %xmm15, %xmm15               # 0.0
    
    movq    %rdi, %r11                   # n
    movq    %rsi, %r10                   # q
    movq    %rdx, %r9                    # flat
    xorl    %r8d, %r8d                   # i = 0
    
.Louter:
    cmpq    %r11, %r8
    jge     .Ldone
    
    movapd  %xmm14, %xmm7                # m = 1.0
    
    leaq    -1(%r8), %rax                # ii = i-1
    leaq    2(%rax), %rcx                # end = i+2
    
.Lii_loop:
    cmpq    %rcx, %rax
    jge     .Lii_done
    
    movq    %rax, %rbx
    imulq   $7, %rbx                     # rbx = 7*ii
    
    # dp = Q(ii+1, PRES) - Q(ii-1, PRES)
    movsd   256(%r10,%rbx,8), %xmm0
    movsd   144(%r10,%rbx,8), %xmm1
    subsd   %xmm1, %xmm0                 # dp
    
    # ad = |dp|
    movapd  %xmm0, %xmm4
    andpd   .Labs_mask(%rip), %xmm4
    
    # dp2 = Q(ii+2, PRES) - Q(ii-2, PRES)
    movsd   312(%r10,%rbx,8), %xmm0
    movsd   88(%r10,%rbx,8), %xmm1
    subsd   %xmm1, %xmm0                 # dp2
    
    # ad2 = |dp2|
    andpd   .Labs_mask(%rip), %xmm0
    
    # max(ad2, 1e-99)
    comisd  %xmm10, %xmm0
    jae     .Lmax_ok
    movapd  %xmm10, %xmm0
.Lmax_ok:
    
    # beta = ad / max(ad2, 1e-99)
    movapd  %xmm4, %xmm1
    divsd   %xmm0, %xmm1                 # beta
    
    # z = ad / (gamma * P)
    movsd   208(%r10,%rbx,8), %xmm0      # gamma
    movsd   200(%r10,%rbx,8), %xmm2      # pressure
    mulsd   %xmm2, %xmm0                 # gamma * P
    movapd  %xmm4, %xmm2
    divsd   %xmm0, %xmm2                 # z
    
    # f = (0.85 - beta) / 0.10
    movapd  %xmm13, %xmm0
    subsd   %xmm1, %xmm0                 # 0.85 - beta
    divsd   %xmm9, %xmm0                 # f
    
    # Clamp f to [0,1]
    comisd  %xmm14, %xmm0
    jbe     .Lf_not_gt_1
    movapd  %xmm14, %xmm0
.Lf_not_gt_1:
    comisd  %xmm15, %xmm0
    jae     .Lf_not_lt_0
    movapd  %xmm15, %xmm0
.Lf_not_lt_0:
    movapd  %xmm0, %xmm6                 # f
    
    # Check VX(ii+1) < VX(ii-1)
    movsd   232(%r10,%rbx,8), %xmm0      # VX(ii+1)
    movsd   120(%r10,%rbx,8), %xmm1      # VX(ii-1)
    ucomisd %xmm1, %xmm0
    jb      .Lwith_fz                    # jump if VX(ii+1) < VX(ii-1)
    
    # else: f = 1.0
    movapd  %xmm14, %xmm6
    jmp     .Lupdate_m
    
.Lwith_fz:
    # fz = (0.75 - z) / 0.50
    movapd  %xmm12, %xmm0
    subsd   %xmm2, %xmm0                 # 0.75 - z
    divsd   %xmm11, %xmm0                # fz = (0.75-z)/0.50
    
    # Clamp fz to [0,1] (but only clamp to 1, not to 0, per C code)
    comisd  %xmm14, %xmm0
    jbe     .Lfz_not_gt_1
    movapd  %xmm14, %xmm0
.Lfz_not_gt_1:
    # Note: don't clamp fz to 0 here since C code only clamps to 1
    
    # f = max(f, fz)
    comisd  %xmm6, %xmm0                 # fz vs f
    jbe     .Lf_already_max
    movapd  %xmm0, %xmm6
.Lf_already_max:
    
.Lupdate_m:
    # m = min(m, f)
    comisd  %xmm7, %xmm6
    jae     .Lm_already_min
    movapd  %xmm6, %xmm7
.Lm_already_min:
    
    incq    %rax
    jmp     .Lii_loop
    
.Lii_done:
    movsd   %xmm7, (%r9,%r8,8)
    incq    %r8
    jmp     .Louter
    
.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
