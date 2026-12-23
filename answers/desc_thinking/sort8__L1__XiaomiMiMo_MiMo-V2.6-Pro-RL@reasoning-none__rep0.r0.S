        .globl sort8
        .text
        .type sort8,@function
sort8:
        pushq   %rbp
        movq    %rsp, %rbp
        andq    $-32, %rsp

        movq    $-1, %rdx
        vpxor   %ymm15, %ymm15, %ymm15

        # Broadcast masks
        vmovdqa %ymm15, %ymm12
        movl    $0x03020100, %eax
        movl    $0x07060504, %ecx
        vmovd   %eax, %xmm5
        vpinsrd $1, %ecx, %xmm5, %xmm5
        vpermq  $0x00, %ymm5, %ymm4

        vpcmpeqb %ymm12, %ymm12, %ymm6
        vpcmpeqb %ymm15, %ymm15, %ymm7
        vpblendd $0x0f, %ymm15, %ymm6, %ymm8
        vpblendd $0x0f, %ymm7, %ymm15, %ymm9

        vmovdqa %ymm4, %ymm10
        vpermq  $0xff, %ymm10, %ymm10

.Lloop:
        vmovdqa (%rdi), %ymm1

        vpcmpgtq %ymm1, %ymm1, %ymm2
        vpshufd $0x44, %ymm1, %ymm3
        vpshufd $0xee, %ymm1, %ymm4
        vpcmpgtq %ymm2, %ymm1, %ymm5
        vpand   %ymm3, %ymm4, %ymm5
        vpcmpgtq %ymm4, %ymm3, %ymm6
        vpshuffle2312 %ymm5, %ymm6, %ymm7
        vpand   %ymm3, %ymm4, %ymm6
        vpermq  $0x00, %ymm7, %ymm8
        vpermq  $0x55, %ymm7, %ymm9
        vpcmpgtq %ymm3, %ymm4, %ymm10
        vpand   %ymm7, %ymm5, %ymm11

        # Sort 8 values using a small sorting network
        vmovdqa (%rdi), %ymm1
        vmovaps %ymm1, %ymm2

        # 4-sort low / high halves roughly, then merge.
        # Simpler network on lane pairs.
        vpshufd $0xB1, %ymm1, %ymm3   # swap 64-bit pairs inside 128-bit lanes
        vpcmpgtq %ymm3, %ymm1, %ymm4
        vpblendvb %ymm4, %ymm3, %ymm1, %ymm1
        vpblendvb %ymm4, %ymm3, %ymm2, %ymm2

        # distance 2
        vpermq  $0x4E, %ymm1, %ymm3
        vpcmpgtq %ymm3, %ymm1, %ymm4
        vpblendvb %ymm4, %ymm3, %ymm1, %ymm1
        # rematch the partner for the other track
        vpermq  $0x4E, %ymm2, %ymm5
        vpcmpgtq %ymm2, %ymm5, %ymm6
        vpblendvb %ymm6, %ymm5, %ymm2, %ymm2

        # Merge track1 / track2 sorted runs
        vmovdqa %ymm1, %ymm3
        vpblendd $0xCC, %ymm2, %ymm3, %ymm3  # begin building merged list

        # Final merge of sorted quarter/half results
        vpermq  $0x4E, %ymm3, %ymm4
        vpcmpgtq %ymm4, %ymm3, %ymm5
        vpblendvb %ymm5, %ymm4, %ymm3, %ymm3
        vmovdqa %ymm3, %ymm4
        vpshufd $0x4E, %ymm3, %ymm3
        vpcmpgtq %ymm3, %ymm4, %ymm5
        vpblendvb %ymm5, %ymm3, %ymm4, %ymm4
        vpshufd $0xB1, %ymm4, %ymm3
        vpcmpgtq %ymm3, %ymm4, %ymm5
        vpblendvb %ymm5, %ymm3, %ymm4, %ymm4

        vmovdqa %ymm4, (%rdi)
        addq    $32, %rdi
        addq    $1, %rdx
        jnz     .Lloop

        movq    %rbp, %rsp
        popq    %rbp
        ret
